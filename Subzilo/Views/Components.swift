import SwiftUI
import AVFoundation
import PhotosUI
import UniformTypeIdentifiers

struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer?

    func makeUIView(context: Context) -> PlayerUIView {
        let view = PlayerUIView()
        view.player = player
        return view
    }

    func updateUIView(_ uiView: PlayerUIView, context: Context) {
        uiView.player = player
    }

    final class PlayerUIView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }

        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

        var player: AVPlayer? {
            get { playerLayer.player }
            set {
                playerLayer.player = newValue
                playerLayer.videoGravity = .resizeAspectFill
                backgroundColor = .black
            }
        }
    }
}

@MainActor
@Observable
final class PlayerClock {
    let player: AVPlayer
    var currentMs = 0
    var isPlaying = false
    var isMuted: Bool {
        didSet {
            player.isMuted = isMuted
            UserDefaults.standard.set(isMuted, forKey: Self.mutedKey)
        }
    }

    private static let mutedKey = "videoMuted"
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?

    init(url: URL) {
        // The default session category (soloAmbient) follows the Ring/Silent switch, so videos played silently.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        player = AVPlayer(url: url)
        isMuted = UserDefaults.standard.bool(forKey: Self.mutedKey)
        player.isMuted = isMuted
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: 30),
            queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated {
                self?.currentMs = max(0, Int(CMTimeGetSeconds(time) * 1000))
            }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification,
            object: player.currentItem,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.isPlaying = false
            }
        }
    }

    private var ranges: [ClipRange] = []
    private var boundaryObserver: Any?

    /// Plays only the kept pieces: AVPlayer stops at `forwardPlaybackEndTime` after the last one,
    /// and a boundary observer jumps over each deleted gap.
    func setRanges(_ ranges: [ClipRange], durationMs: Int) {
        self.ranges = ranges
        if let boundaryObserver {
            player.removeTimeObserver(boundaryObserver)
            self.boundaryObserver = nil
        }
        let endMs = ranges.last.map(\.end).flatMap { $0 < durationMs ? $0 : nil }
        player.currentItem?.forwardPlaybackEndTime = endMs.map { CMTime(value: Int64($0), timescale: 1000) } ?? .invalid
        guard ranges.count > 1 else { return }
        let ends = ranges.dropLast().map { NSValue(time: CMTime(value: Int64($0.end), timescale: 1000)) }
        boundaryObserver = player.addBoundaryTimeObserver(forTimes: ends, queue: .main) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.isPlaying else { return }
                let ms = Int(CMTimeGetSeconds(self.player.currentTime()) * 1000)
                if let next = self.ranges.first(where: { $0.start > ms }) { self.seek(to: next.start) }
            }
        }
    }

    func toggle() {
        if isPlaying {
            pause()
        } else {
            let firstMs = ranges.first?.start ?? 0
            let atEnd: Bool
            if let lastMs = ranges.last?.end, player.currentItem?.forwardPlaybackEndTime.isValid == true {
                atEnd = currentMs >= lastMs - 40
            } else if let duration = player.currentItem?.duration, duration.isNumeric {
                atEnd = player.currentTime() >= duration
            } else {
                atEnd = false
            }
            if atEnd || currentMs < firstMs {
                seek(to: firstMs)
            } else if !ranges.isEmpty, !ranges.contains(where: { $0.contains(currentMs) }),
                      let next = ranges.first(where: { $0.start > currentMs }) {
                seek(to: next.start)
            }
            player.play()
            isPlaying = true
        }
    }

    func pause() {
        player.pause()
        isPlaying = false
    }

    /// `exact: false` lets AVPlayer snap to a nearby frame, which keeps rapid scrubbing responsive.
    func seek(to ms: Int, exact: Bool = true) {
        let clamped = max(0, ms)
        let tolerance = exact ? CMTime.zero : CMTime(value: 1, timescale: 10)
        player.seek(
            to: CMTime(value: Int64(clamped), timescale: 1000),
            toleranceBefore: tolerance,
            toleranceAfter: tolerance
        )
        currentMs = clamped
    }

    func remove() {
        pause()
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
            self.timeObserver = nil
        }
        if let boundaryObserver {
            player.removeTimeObserver(boundaryObserver)
            self.boundaryObserver = nil
        }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
    }
}

struct CaptionOverlay: UIViewRepresentable {
    let phrases: [Phrase]
    let style: CaptionStyle
    let language: String?
    let currentMs: Int
    var canvas = CaptionLayout.canvas

    func makeUIView(context: Context) -> CaptionCanvasView {
        let view = CaptionCanvasView()
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ view: CaptionCanvasView, context: Context) {
        view.update(phrases: phrases, style: style, language: language, canvas: canvas, ms: currentMs)
    }

    /// Redraws only when the visible phrase or active word changes, not on every player tick.
    final class CaptionCanvasView: UIView {
        private struct Source: Equatable {
            let phrases: [Phrase]
            let style: CaptionStyle
            let language: String?
            let canvas: CGSize
        }

        private var payload: CaptionRenderPayload?
        private var source: Source?
        private var ms = 0
        private var drawnKey: String?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isOpaque = false
            backgroundColor = .clear
            isUserInteractionEnabled = false
            contentMode = .redraw
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        func update(phrases: [Phrase], style: CaptionStyle, language: String?, canvas: CGSize, ms: Int) {
            let next = Source(phrases: phrases, style: style, language: language, canvas: canvas)
            if source != next {
                source = next
                payload = CaptionRenderPayload(
                    layout: CaptionLayout(phrases: phrases, style: style, canvas: canvas, language: language)
                )
                drawnKey = nil
            }
            self.ms = ms
            let state = payload?.layout.state(at: ms)
            let key = "\(state?.phrase.phraseID.uuidString ?? "-")|\(state?.activeWord?.uuidString ?? "-")"
            if key != drawnKey {
                drawnKey = key
                setNeedsDisplay()
            }
        }

        override func draw(_ rect: CGRect) {
            guard let payload, let context = UIGraphicsGetCurrentContext(), bounds.width > 0 else { return }
            context.translateBy(x: 0, y: bounds.height)
            context.scaleBy(x: 1, y: -1)
            let scale = bounds.width / payload.layout.canvas.width
            context.scaleBy(x: scale, y: scale)
            CaptionTextRenderer.render(payload, time: Double(ms) / 1000, in: context)
        }
    }
}

/// A short sample line drawn by the real caption renderer, so a tile always matches the export.
struct CaptionSwatch: View {
    let style: CaptionStyle
    var text = "Say it loud"
    /// Tile width ÷ height; the sample text is scaled up so it reads at tile size.
    var aspect: CGFloat = 0.78
    var magnify: Double = 2.4
    /// Moment of the sample sentence to draw; each sample word lasts 300 ms.
    var currentMs = 750

    var body: some View {
        let words = text.split(separator: " ").enumerated().map { index, word in
            Word(text: String(word), startMs: index * 300, endMs: (index + 1) * 300)
        }
        var sample = style
        sample.fontSize = style.fontSize * magnify
        sample.position = .center
        sample.center = nil
        return ZStack {
            LinearGradient(colors: [Color(hex: 0x2A3350), Color(hex: 0x0C0F18)], startPoint: .top, endPoint: .bottom)
            CaptionOverlay(
                phrases: [Phrase(words: words)],
                style: sample,
                language: nil,
                currentMs: currentMs,
                canvas: CGSize(width: 1080, height: 1080 / aspect)
            )
            // The caption safe area sits above the canvas centre; shift it so the sample reads as centred.
            .visualEffect { content, proxy in content.offset(y: proxy.size.height * 0.04) }
        }
    }
}

struct WaveformView: View {
    let samples: [Float]
    var progress: Double = 0

    var body: some View {
        Canvas { context, size in
            let count = max(1, samples.count)
            let step = size.width / CGFloat(count)
            let played = Int(Double(count) * min(max(progress, 0), 1))
            for index in 0..<count {
                let value = samples.isEmpty ? 0.18 : CGFloat(samples[index])
                let height = max(2, value * size.height)
                let rect = CGRect(
                    x: CGFloat(index) * step,
                    y: (size.height - height) / 2,
                    width: max(1, step * 0.55),
                    height: height
                )
                context.fill(
                    Path(roundedRect: rect, cornerRadius: 1),
                    with: .color(index < played ? Ink.lime.opacity(0.85) : Color.white.opacity(0.18))
                )
            }
        }
    }
}

struct ProjectThumb: View {
    let url: URL?

    var body: some View {
        LinearGradient(
            colors: [Color(hex: 0x1B2236), Color(hex: 0x0A0D14)],
            startPoint: .top,
            endPoint: .bottom
        )
        .overlay {
            if let url, let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "play.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
        .clipped()
    }
}

struct SafeGuides: View {
    var body: some View {
        GeometryReader { geo in
            let insetX = geo.size.width * 0.08
            let insetTop = geo.size.height * 0.12
            let insetBottom = geo.size.height * 0.20
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(
                    Ink.lime.opacity(0.55),
                    style: StrokeStyle(lineWidth: 1, dash: [5, 5])
                )
                .padding(EdgeInsets(top: insetTop, leading: insetX, bottom: insetBottom, trailing: insetX))
        }
        .allowsHitTesting(false)
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [URL]
    var onComplete: ((Bool) -> Void)?

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in
            onComplete?(completed)
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct ClipTransferable: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            // A unique folder keeps the original file name, which becomes the project title.
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let destination = folder.appendingPathComponent(received.file.lastPathComponent)
            try FileManager.default.copyItem(at: received.file, to: destination)
            return ClipTransferable(url: destination)
        }
    }
}

struct FlowSegmented<T: Hashable>: View {
    let options: [T]
    let title: (T) -> String
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                Button {
                    selection = option
                } label: {
                    Text(title(option))
                        .font(.app(11, selection == option ? .semibold : .regular))
                        .foregroundStyle(selection == option ? Color(hex: 0x0A0B10) : Ink.dim)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background {
                            if selection == option {
                                Capsule().fill(Ink.text)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }
}

/// Text layers drawn by the export renderer, so the preview matches the video.
struct TextLayersOverlay: UIViewRepresentable {
    let texts: [TextLayer]

    func makeUIView(context: Context) -> CanvasView {
        let view = CanvasView()
        view.texts = texts
        return view
    }

    func updateUIView(_ view: CanvasView, context: Context) {
        if view.texts != texts {
            view.texts = texts
            view.setNeedsDisplay()
        }
    }

    final class CanvasView: UIView {
        var texts: [TextLayer] = []
        private let canvas = CaptionLayout.canvas

        override init(frame: CGRect) {
            super.init(frame: frame)
            isOpaque = false
            backgroundColor = .clear
            isUserInteractionEnabled = false
            contentMode = .redraw
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override func draw(_ rect: CGRect) {
            guard !texts.isEmpty, let context = UIGraphicsGetCurrentContext(), bounds.width > 0 else { return }
            context.translateBy(x: 0, y: bounds.height)
            context.scaleBy(x: 1, y: -1)
            let scale = bounds.width / canvas.width
            context.scaleBy(x: scale, y: scale)
            CaptionTextRenderer.renderTexts(texts, canvas: canvas, in: context)
        }
    }
}
