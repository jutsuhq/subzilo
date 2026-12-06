import SwiftUI

/// Walkthrough of the editor controls, shown on the first editor visit and from the header help button.
struct EditorGuide: View {
    var onDone: () -> Void
    @State private var page = 0

    private struct Row: Identifiable {
        let icon: String
        let title: String
        let detail: String
        var id: String { title }
    }

    private struct Page {
        let title: String
        let rows: [Row]
    }

    private let pages: [Page] = [
        Page(title: "Preview", rows: [
            Row(icon: "play.fill", title: "Tap the video", detail: "Play or pause"),
            Row(icon: "arrow.up.and.down.and.arrow.left.and.right", title: "Drag the caption", detail: "Lines show when it snaps to the center or safe zones"),
        ]),
        Page(title: "Timeline", rows: [
            Row(icon: "waveform", title: "Drag the waveform", detail: "Scrub through the clip"),
            Row(icon: "textformat", title: "Tap a word", detail: "Edit, retime, recolor, split or delete it. Double-tap to edit its text"),
            Row(icon: "speaker.wave.2", title: "Speaker", detail: "Mute the preview. Export keeps the sound"),
        ]),
        Page(title: "Tools", rows: [
            Row(icon: "paintbrush", title: "Style", detail: "Font, colors, highlight, words on screen, position"),
            Row(icon: "textformat", title: "Text", detail: "Add your own text with a font, color and fill. Tap it to edit, drag to move"),
            Row(icon: "scissors", title: "Trim", detail: "Drag the frame edges on the waveform to cut the clip"),
            Row(icon: "rectangle.dashed", title: "Safe zones", detail: "Area free of TikTok, Reels and Shorts buttons"),
        ]),
        Page(title: "Look and export", rows: [
            Row(icon: "square.grid.2x2", title: "Presets", detail: "One tap applies a complete look"),
            Row(icon: "square.and.arrow.up", title: "Export", detail: "Save to Photos, share, or save an SRT file"),
        ]),
    ]

    var body: some View {
        ZStack {
            ScreenBackground()
            VStack(spacing: 0) {
                HStack {
                    MonoLabel(text: "\(page + 1) / \(pages.count)")
                    Spacer()
                    if page < pages.count - 1 {
                        Button("SKIP", action: onDone)
                            .font(.mono(9.5))
                            .tracking(1.1)
                            .foregroundStyle(Ink.dim)
                    }
                }
                .frame(height: 44)

                TabView(selection: $page) {
                    ForEach(pages.indices, id: \.self) { index in
                        content(index).tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                HStack(spacing: 6) {
                    ForEach(pages.indices, id: \.self) { index in
                        Capsule()
                            .fill(index == page ? Ink.lime : Color.white.opacity(0.18))
                            .frame(width: index == page ? 18 : 6, height: 6)
                    }
                }
                .animation(.easeOut(duration: 0.2), value: page)
                .padding(.bottom, Space.m)

                Button(page < pages.count - 1 ? "Next" : "Start editing") {
                    if page < pages.count - 1 {
                        withAnimation(.easeOut(duration: 0.25)) { page += 1 }
                    } else {
                        onDone()
                    }
                }
                .buttonStyle(PrimaryCapsuleStyle())
            }
            .padding(.horizontal, Space.margin)
            .padding(.bottom, Space.m)
        }
        .presentationBackground(Ink.bg)
    }

    private func content(_ index: Int) -> some View {
        VStack(alignment: .leading, spacing: Space.l) {
            illustration(index)
                .frame(maxWidth: .infinity)
                .frame(height: 230)
                .glassCard(24)

            Text(pages[index].title)
                .font(.app(28, .semibold))
                .tracking(-0.8)
                .foregroundStyle(Ink.text)

            VStack(alignment: .leading, spacing: Space.m) {
                ForEach(pages[index].rows) { row in
                    HStack(spacing: Space.s) {
                        Image(systemName: row.icon)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Ink.lime)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Ink.lime.opacity(0.10)))
                            .overlay(Circle().strokeBorder(Ink.lime.opacity(0.24), lineWidth: 1))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.title)
                                .font(.app(14, .semibold))
                                .foregroundStyle(Ink.text)
                            Text(row.detail)
                                .font(.app(13))
                                .foregroundStyle(Ink.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, Space.s)
    }

    @ViewBuilder
    private func illustration(_ index: Int) -> some View {
        switch index {
        case 0: previewIllustration
        case 1: timelineIllustration
        case 2: toolsIllustration
        default: exportIllustration
        }
    }

    private var previewIllustration: some View {
        CaptionSwatch(style: CaptionPreset.allCases[0].style, aspect: 9.0 / 16.0, magnify: 1.6)
            .frame(width: 112, height: 199)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            .overlay {
                Image(systemName: "hand.point.up.left.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(Ink.text)
                    .shadow(color: .black.opacity(0.6), radius: 6)
                    .offset(x: 26, y: 26)
            }
    }

    private var timelineIllustration: some View {
        let samples: [Float] = (0..<48).map { 0.3 + 0.6 * Float(abs(sin(Double($0) * 0.7))) }
        let words = ["Every", "word", "lands", "right"]
        return VStack(spacing: Space.s) {
            ZStack(alignment: .leading) {
                WaveformView(samples: samples, progress: 0.4)
                    .padding(.vertical, 6)
                GeometryReader { geo in
                    Capsule()
                        .fill(Ink.lime)
                        .frame(width: 3)
                        .overlay(alignment: .top) {
                            Circle().fill(Ink.lime).frame(width: 11, height: 11).offset(y: -4)
                        }
                        .offset(x: geo.size.width * 0.4 - 1.5)
                }
            }
            .frame(height: 40)

            HStack(spacing: Space.xxs) {
                ForEach(words.indices, id: \.self) { index in
                    Text(words[index])
                        .font(.app(10.5, .medium))
                        .foregroundStyle(index == 1 ? Ink.text : Ink.muted)
                        .padding(.horizontal, Space.xs)
                        .frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 7).fill(index == 1 ? Ink.lime.opacity(0.16) : Color.white.opacity(0.07)))
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                }
            }
        }
        .padding(.horizontal, Space.l)
    }

    private var toolsIllustration: some View {
        HStack(spacing: 0) {
            ForEach([("paintbrush", "Style"), ("textformat", "Text"), ("scissors", "Trim"), ("rectangle.dashed", "Safe zones")], id: \.0) { icon, title in
                VStack(spacing: Space.xxs) {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Ink.text)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                        .overlay(Circle().strokeBorder(Ink.line, lineWidth: 1))
                    Text(title)
                        .font(.app(10.5, .medium))
                        .foregroundStyle(Ink.text.opacity(0.75))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, Space.s)
    }

    private var exportIllustration: some View {
        VStack(spacing: Space.m) {
            HStack(spacing: Space.xs) {
                ForEach(Array(CaptionPreset.allCases.prefix(4).enumerated()), id: \.offset) { index, preset in
                    CaptionSwatch(style: preset.style)
                        .frame(width: 56, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(
                            index == 0 ? Ink.lime : Color.white.opacity(0.10),
                            lineWidth: index == 0 ? 1.5 : 1
                        ))
                }
            }
            Text("Export")
                .font(.app(13, .semibold))
                .foregroundStyle(Color(hex: 0x0A0B10))
                .padding(.horizontal, Space.m)
                .frame(height: 34)
                .background(Capsule().fill(Ink.text))
        }
    }
}
