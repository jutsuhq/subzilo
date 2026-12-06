import AVFoundation
import CoreImage
import CoreText
import UIKit

struct CaptionRenderPayload {
    let layout: CaptionLayout
    var texts: [TextLayer] = []
}

/// Carries the per-export caption payload to the compositor, so concurrent exports never share state.
/// Immutable after init, so sharing it with AVFoundation's render threads is safe.
final class CaptionInstruction: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    let timeRange: CMTimeRange
    let enablePostProcessing = false
    let containsTweening = true
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID = kCMPersistentTrackID_Invalid
    let payload: CaptionRenderPayload
    /// Source → render transform in Core Image's bottom-left coordinate space.
    let imageTransform: CGAffineTransform

    init(timeRange: CMTimeRange, trackID: CMPersistentTrackID, payload: CaptionRenderPayload, imageTransform: CGAffineTransform) {
        self.timeRange = timeRange
        self.requiredSourceTrackIDs = [NSNumber(value: trackID)]
        self.payload = payload
        self.imageTransform = imageTransform
    }
}

final class CaptionCompositor: NSObject, AVVideoCompositing {
    let sourcePixelBufferAttributes: [String: any Sendable]? = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
    ]

    let requiredPixelBufferAttributesForRenderContext: [String: any Sendable] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
    ]

    /// AVFoundation calls `renderContextChanged` and `startRequest` on different threads.
    private let lock = NSLock()
    private var _renderContext: AVVideoCompositionRenderContext?
    private var renderContext: AVVideoCompositionRenderContext? {
        lock.withLock { _renderContext }
    }
    private let ciContext = CIContext(options: [.cacheIntermediates: false])
    private let colorSpace = CGColorSpaceCreateDeviceRGB()

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {
        lock.withLock { _renderContext = newRenderContext }
    }

    func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        guard let renderContext,
              let instruction = request.videoCompositionInstruction as? CaptionInstruction,
              let output = renderContext.newPixelBuffer() else {
            request.finish(with: NSError(domain: "Subzilo.Compositor", code: 1))
            return
        }

        let bounds = CGRect(origin: .zero, size: renderContext.size)
        // A new pixel buffer holds whatever was in memory, so a missing source frame becomes black.
        let image = request.sourceTrackIDs.first
            .flatMap { request.sourceFrame(byTrackID: $0.int32Value) }
            .map { CIImage(cvPixelBuffer: $0).transformed(by: instruction.imageTransform) }
            ?? CIImage(color: .black).cropped(to: bounds)
        ciContext.render(image, to: output, bounds: bounds, colorSpace: colorSpace)

        CaptionTextRenderer.draw(
            instruction.payload,
            time: request.compositionTime.seconds,
            into: output
        )

        request.finish(withComposedVideoFrame: output)
    }

    func cancelAllPendingVideoCompositionRequests() {}
}

/// Draws one caption frame. Export and the editor preview both call `render`, so they always match.
/// The context must use a bottom-left origin with one unit per point of the layout's canvas.
enum CaptionTextRenderer {
    private static let dark = UIColor(hex: 0x0A0B10)

    static func draw(_ payload: CaptionRenderPayload, time: Double, into buffer: CVPixelBuffer) {
        let ms = milliseconds(time)
        guard payload.layout.state(at: ms) != nil || payload.texts.contains(where: { $0.isVisible(at: ms) }) else { return }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return }

        let width = CVPixelBufferGetWidth(buffer)
        let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let context = CGContext(
            data: base,
            width: width,
            height: CVPixelBufferGetHeight(buffer),
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: bitmapInfo
        ) else { return }

        let scale = CGFloat(width) / payload.layout.canvas.width
        context.scaleBy(x: scale, y: scale)
        render(payload, time: time, in: context)
    }

    /// Rounded, not truncated: 0.29 s is 289.999… in floating point and would land a frame late.
    static func milliseconds(_ time: Double) -> Int { Int((time * 1000).rounded()) }

    static func render(_ payload: CaptionRenderPayload, time: Double, in context: CGContext) {
        let ms = milliseconds(time)
        if let state = payload.layout.state(at: ms) {
            renderCaptions(payload, state: state, ms: ms, in: context)
        }
        renderTexts(payload.texts.filter { $0.isVisible(at: ms) }, canvas: payload.layout.canvas, in: context)
    }

    /// Draws text layers on top of everything else, in the same bottom-left canvas space as captions.
    static func renderTexts(_ texts: [TextLayer], canvas: CGSize, in context: CGContext) {
        let deviceScale = hypot(context.ctm.a, context.ctm.b)
        for layer in texts where !layer.isEmpty {
            let layout = TextLayerLayout(layer, canvas: canvas)
            let color = UIColor(hexString: layer.textHex)
            let flip = { (rect: CGRect) in CGRect(x: rect.minX, y: canvas.height - rect.maxY, width: rect.width, height: rect.height) }
            context.saveGState()
            defer { context.restoreGState() }
            if let rotation = layer.rotation, rotation != 0 {
                let center = CGPoint(x: layout.rect.midX, y: canvas.height - layout.rect.midY)
                context.translateBy(x: center.x, y: center.y)
                // The context's y axis points up, so a clockwise turn on screen is a negative angle here.
                context.rotate(by: -rotation)
                context.translateBy(x: -center.x, y: -center.y)
            }
            if layer.fill != .none {
                let fillColor = UIColor(hexString: layer.fillHex).withAlphaComponent(layer.fill.alpha)
                for line in layout.lines where !line.text.isEmpty {
                    let rect = line.rect.insetBy(dx: -layout.padding.width, dy: -layout.padding.height)
                    fill(flip(rect), radius: layout.fontSize * 0.24, color: fillColor, in: context)
                }
            }
            for line in layout.lines where !line.text.isEmpty {
                text(line.text, font: layout.font, fontSize: layout.fontSize, color: color, effect: layer.effect, accent: color, deviceScale: deviceScale, at: CGPoint(x: line.rect.minX, y: canvas.height - line.baseline), in: context)
            }
        }
    }

    private static func renderCaptions(_ payload: CaptionRenderPayload, state: (phrase: CaptionLayout.PhraseBox, activeWord: UUID?), ms: Int, in context: CGContext) {
        let layout = payload.layout
        let style = payload.layout.style
        let canvasHeight = layout.canvas.height
        let flip = { (rect: CGRect) in CGRect(x: rect.minX, y: canvasHeight - rect.maxY, width: rect.width, height: rect.height) }
        let accent = UIColor(hexString: style.colorHex)
        let textColor = UIColor(hexString: style.textHex)
        // Shadow blur is in device space, so it has to follow the context's own scale.
        let deviceScale = hypot(context.ctm.a, context.ctm.b)

        switch style.background {
        case .none, .line:
            break
        case .block:
            let rect = flip(state.phrase.rect.insetBy(dx: -layout.fontSize * 0.45, dy: -layout.fontSize * 0.28))
            fill(rect, radius: layout.fontSize * 0.32, color: UIColor.black.withAlphaComponent(0.6), in: context)
        }

        for line in state.phrase.lines {
            if style.background == .line {
                fill(flip(line.rect.insetBy(dx: -14, dy: -4)), radius: max(8, layout.fontSize * 0.18), color: UIColor.black.withAlphaComponent(0.72), in: context)
            }

            for part in line.parts {
                let range = layout.wordIntervals[part.wordID]
                if style.highlight == .reveal, let range, ms < range.lowerBound { continue }
                let active = state.activeWord == part.wordID
                let origin = CGPoint(x: part.rect.minX, y: canvasHeight - line.baseline)

                // A colour set on the word itself wins over the highlight colour.
                switch (style.highlight, active) {
                case (.box, true):
                    let boxColor = layout.wordColors[part.wordID] ?? accent
                    fill(flip(part.rect.insetBy(dx: -layout.pillPadding, dy: -2)), radius: max(6, layout.fontSize * 0.16), color: boxColor, in: context)
                    text(part.text, font: layout.font, fontSize: layout.fontSize, color: boxColor.isLight ? dark : .white, effect: .none, accent: accent, deviceScale: deviceScale, at: origin, in: context)
                case (.pop, true):
                    let center = CGPoint(x: part.rect.midX, y: canvasHeight - part.rect.midY)
                    context.saveGState()
                    context.translateBy(x: center.x, y: center.y)
                    context.scaleBy(x: 1.08, y: 1.08)
                    context.translateBy(x: -center.x, y: -center.y)
                    text(part.text, font: layout.font, fontSize: layout.fontSize, color: layout.wordColors[part.wordID] ?? accent, effect: style.effect, accent: accent, deviceScale: deviceScale, at: origin, in: context)
                    context.restoreGState()
                case (.color, true):
                    text(part.text, font: layout.font, fontSize: layout.fontSize, color: layout.wordColors[part.wordID] ?? accent, effect: style.effect, accent: accent, deviceScale: deviceScale, at: origin, in: context)
                default:
                    let color = layout.wordColors[part.wordID] ?? textColor
                    text(part.text, font: layout.font, fontSize: layout.fontSize, color: color, effect: style.effect, accent: accent, deviceScale: deviceScale, at: origin, in: context)
                }
            }
        }
    }

    private static func text(
        _ string: String,
        font: UIFont,
        fontSize: CGFloat,
        color: UIColor,
        effect: CaptionEffect,
        accent: UIColor,
        deviceScale: CGFloat,
        at point: CGPoint,
        in context: CGContext
    ) {
        context.saveGState()
        defer { context.restoreGState() }
        switch effect {
        case .none:
            break
        case .shadow:
            context.setShadow(offset: .zero, blur: fontSize * 0.22 * deviceScale, color: UIColor.black.withAlphaComponent(0.85).cgColor)
        case .outline:
            context.setLineJoin(.round)
            // A positive stroke width strokes without filling; the fill pass below covers the inner half.
            line(string, font: font, color: .black, strokeWidth: 22, at: point, in: context)
        case .glow:
            context.setShadow(offset: .zero, blur: fontSize * 0.45 * deviceScale, color: accent.withAlphaComponent(0.95).cgColor)
            line(string, font: font, color: color, strokeWidth: 0, at: point, in: context)
        }
        line(string, font: font, color: color, strokeWidth: 0, at: point, in: context)
    }

    private static func line(_ text: String, font: UIFont, color: UIColor, strokeWidth: CGFloat, at point: CGPoint, in context: CGContext) {
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            kCTForegroundColorAttributeName as NSAttributedString.Key: color.cgColor
        ]
        if strokeWidth > 0 {
            attributes[kCTStrokeWidthAttributeName as NSAttributedString.Key] = strokeWidth
            attributes[kCTStrokeColorAttributeName as NSAttributedString.Key] = color.cgColor
        }
        context.textPosition = point
        CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes)), context)
    }

    private static func fill(_ rect: CGRect, radius: CGFloat, color: UIColor, in context: CGContext) {
        let radius = min(radius, rect.height / 2, rect.width / 2)
        context.setFillColor(color.cgColor)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.fillPath()
    }
}

private extension UIColor {
    var isLight: Bool {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return 0.299 * red + 0.587 * green + 0.114 * blue > 0.6
    }
}
