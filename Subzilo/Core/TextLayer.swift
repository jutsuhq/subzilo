import Foundation
import UIKit

enum TextFill: String, Codable, CaseIterable {
    case none, solid, soft

    /// Alpha of the fill colour behind each line.
    var alpha: CGFloat {
        switch self {
        case .none: 0
        case .solid: 1
        case .soft: 0.55
        }
    }
}

enum TextAlign: String, Codable, CaseIterable {
    case left, center, right

    var icon: String {
        switch self {
        case .left: "text.alignleft"
        case .center: "text.aligncenter"
        case .right: "text.alignright"
        }
    }
}

/// Free text placed on the video.
struct TextLayer: Codable, Identifiable, Hashable {
    var id = UUID()
    var text = ""
    var font: CaptionFont = .heavy
    /// Point size on the 1080-wide canvas.
    var fontSize: Double = 84
    /// Clockwise turn around the text's centre, in radians; nil is upright.
    var rotation: Double?
    var textHex = "#FFFFFF"
    var fillHex = "#0A0B10"
    var fill: TextFill = .none
    var align: TextAlign = .center
    var effect: CaptionEffect = .none
    var center = CaptionCenter(x: 0.5, y: 0.4)
    /// Shown from this time on the exported clip's timeline; nil is from the start.
    var startMs: Int?
    /// Hidden from this time on the exported clip's timeline; nil is until the end.
    var endMs: Int?

    static let sizeRange: ClosedRange<Double> = 32...320

    /// Common short-form video colours: TikTok red and cyan, Snapchat yellow, system brights, black and white.
    static let palette = [
        "#FFFFFF", "#000000", "#FFFC00", "#FFD60A", "#FF9500", "#FF3B30", "#FE2C55", "#FF2D95",
        "#AF52DE", "#5E5CE6", "#0A84FF", "#25F4EE", "#34C759", "#D4FF4F", "#8E8E93",
    ]

    var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Clamps to the clip and keeps a minimum length; an edge at the clip's start or end stores nil.
    mutating func setTiming(start: Int?, end: Int?, clipMs: Int, minimumMs: Int = 300) {
        guard clipMs > minimumMs else {
            startMs = nil
            endMs = nil
            return
        }
        let start = min(max(start ?? 0, 0), clipMs - minimumMs)
        let end = min(max(end ?? clipMs, start + minimumMs), clipMs)
        startMs = start > 0 ? start : nil
        endMs = end < clipMs ? end : nil
    }

    func isVisible(at outputMs: Int) -> Bool {
        outputMs >= (startMs ?? 0) && outputMs < (endMs ?? .max)
    }

    /// Whether a top-left canvas point falls on the text, its rotation included.
    func contains(_ point: CGPoint, canvas: CGSize, slop: CGFloat) -> Bool {
        let rect = TextLayerLayout(self, canvas: canvas).rect.insetBy(dx: -slop, dy: -slop)
        let angle = -(rotation ?? 0)
        let dx = point.x - rect.midX, dy = point.y - rect.midY
        let local = CGPoint(x: rect.midX + dx * cos(angle) - dy * sin(angle), y: rect.midY + dx * sin(angle) + dy * cos(angle))
        return rect.contains(local)
    }
}

/// Lines of a text layer in top-left canvas coordinates.
struct TextLayerLayout {
    struct Line {
        let text: String
        let rect: CGRect
        let baseline: CGFloat
    }

    let font: UIFont
    let fontSize: CGFloat
    let lines: [Line]
    /// Lines plus the fill padding; also the area that takes taps in the editor.
    let rect: CGRect
    let padding: CGSize

    init(_ layer: TextLayer, canvas: CGSize) {
        let fontSize = CGFloat(layer.fontSize) * canvas.width / 1080
        let font = layer.font.uiFont(fontSize)
        let padding = CGSize(width: fontSize * 0.32, height: fontSize * 0.08)
        self.fontSize = fontSize
        self.font = font
        self.padding = padding
        let maxWidth = canvas.width * 0.84
        let lineHeight = ceil(font.lineHeight * 1.08)
        let width = { (text: String) in (text as NSString).size(withAttributes: [.font: font]).width }

        var texts: [String] = []
        for paragraph in layer.text.components(separatedBy: "\n") {
            var current = ""
            for word in paragraph.split(separator: " ", omittingEmptySubsequences: true) {
                for piece in CaptionLayout.pieces(String(word), font: font, maxWidth: maxWidth) {
                    let candidate = current.isEmpty ? piece : current + " " + piece
                    if !current.isEmpty, width(candidate) > maxWidth {
                        texts.append(current)
                        current = piece
                    } else {
                        current = candidate
                    }
                }
            }
            texts.append(current)
        }

        let widths = texts.map(width)
        let blockWidth = widths.max() ?? 0
        let blockHeight = CGFloat(texts.count) * lineHeight
        let left = canvas.width * layer.center.x - blockWidth / 2
        let top = canvas.height * layer.center.y - blockHeight / 2

        lines = zip(texts, widths).enumerated().map { index, item in
            let x: CGFloat = switch layer.align {
            case .left: left
            case .center: left + (blockWidth - item.1) / 2
            case .right: left + blockWidth - item.1
            }
            let y = top + CGFloat(index) * lineHeight
            return Line(
                text: item.0,
                rect: CGRect(x: x, y: y, width: item.1, height: lineHeight),
                baseline: y + (lineHeight - font.lineHeight) / 2 + font.ascender
            )
        }
        rect = CGRect(x: left, y: top, width: blockWidth, height: blockHeight)
            .insetBy(dx: -padding.width, dy: -padding.height)
    }
}
