import SwiftUI
import AVFoundation
import PhotosUI

struct OnboardingView: View {
    @Environment(AppState.self) private var app
    @State private var step = 0
    @State private var styled = true
    @State private var demoPhrases: [Phrase] = []
    @State private var demoLanguage = "en"

    var body: some View {
        ZStack {
            ScreenBackground()
            VStack(spacing: 0) {
                StepFlow(active: step + 1)
                    .padding(.top, Space.xs)
                    .padding(.bottom, Space.m)

                header

                if step == 0 {
                    promise
                } else {
                    proof
                }

                footer
            }
            .padding(.horizontal, Space.margin)
            .padding(.bottom, Space.m)
        }
        .task {
            if let demo = DemoData.transcript() {
                demoPhrases = demo.phrases
                demoLanguage = demo.language
            }
        }
    }

    @ViewBuilder
    private var header: some View {
        HStack {
            if step == 0 {
                Wordmark()
            } else {
                IconCircle(systemName: "chevron.left", label: "Back") {
                    withAnimation(.easeOut(duration: 0.2)) { step = 0 }
                }
            }
            Spacer()
        }
        .frame(height: 44)
    }

    private var promise: some View {
        VStack(alignment: .leading, spacing: 0) {
            (
                Text("Captions that look ")
                    .font(.app(33, .semibold))
                + Text("edited").font(.serif(37)).foregroundColor(Ink.lime)
                + Text(",\nnot generated.").font(.app(33, .semibold))
            )
            .tracking(-1.1)
            .foregroundStyle(Ink.text)
            .padding(.top, Space.l)

            Text("Styled captions for Reels, Shorts and TikTok.\nOne clip in, a finished video out.")
                .font(.app(14))
                .foregroundStyle(Ink.muted)
                .lineSpacing(4)
                .padding(.top, Space.s)

            GeometryReader { geo in
                let height = min(geo.size.height, geo.size.width * 16 / 9)
                DemoCard(
                    phrases: demoPhrases,
                    language: demoLanguage,
                    styled: styled,
                    size: CGSize(width: height * 9 / 16, height: height),
                    showTimecode: false
                )
                .background {
                    Ellipse()
                        .fill(Ink.lime.opacity(0.16))
                        .blur(radius: 60)
                        .padding(-40)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.top, Space.l)
            .padding(.bottom, Space.xs)
        }
    }

    private var proof: some View {
        VStack(alignment: .leading, spacing: 0) {
            (
                Text("Every word ")
                    .font(.app(33, .semibold))
                + Text("lands").font(.serif(37)).foregroundColor(Ink.lime)
                + Text(".").font(.app(33, .semibold))
            )
            .tracking(-1.1)
            .foregroundStyle(Ink.text)
            .padding(.top, Space.l)

            Text("Word-by-word timing, 11 caption styles, framed for 9:16.")
                .font(.app(14))
                .foregroundStyle(Ink.muted)
                .lineSpacing(3)
                .padding(.top, Space.s)

            HStack {
                Spacer()
                FlowSegmented(options: [true, false], title: { $0 ? "Styled" : "Raw" }, selection: $styled)
                    .frame(width: 168)
                Spacer()
            }
            .padding(.top, Space.s)

            GeometryReader { geo in
                let height = min(geo.size.height, geo.size.width * 16 / 9)
                DemoCard(
                    phrases: demoPhrases,
                    language: demoLanguage,
                    styled: styled,
                    size: CGSize(width: height * 9 / 16, height: height),
                    showTimecode: true
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.top, Space.s)

            VStack(alignment: .leading, spacing: 10) {
                feature("hand.tap", "Double-tap a word to edit it")
                feature("scissors", "Trim, split and cut the clip")
                feature("textformat", "Add text, drag captions anywhere")
                feature("lock", "Made on your iPhone, never uploaded")
                feature("square.and.arrow.up", "Export the video and an SRT file")
            }
            .padding(.top, Space.m)
        }
    }

    private func feature(_ icon: String, _ title: String) -> some View {
        HStack(spacing: Space.s) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Ink.lime)
                .frame(width: 22)
            Text(title)
                .font(.app(14))
                .foregroundStyle(Ink.text.opacity(0.85))
        }
    }

    private var footer: some View {
        VStack(spacing: Space.s) {
            Button {
                if step == 0 {
                    withAnimation(.easeOut(duration: 0.2)) { step = 1 }
                } else {
                    app.push(.modelSetup)
                }
            } label: {
                HStack(spacing: Space.xs) {
                    Text("Continue")
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold))
                }
            }
            .buttonStyle(PrimaryCapsuleStyle())
        }
        .padding(.top, Space.s)
    }
}

struct DemoCard: View {
    let phrases: [Phrase]
    let language: String
    let styled: Bool
    let size: CGSize
    let showTimecode: Bool

    @State private var clock: PlayerClock?

    var body: some View {
        ZStack(alignment: .bottom) {
            if let clock {
                PlayerLayerView(player: clock.player)
                DemoCaption(
                    phrases: phrases,
                    currentMs: clock.currentMs,
                    styled: styled,
                    fontSize: max(12, size.width * 0.105)
                )
                .padding(.horizontal, Space.xs)
                .padding(.bottom, Space.m)
            } else {
                LinearGradient(colors: [Color(hex: 0x1B2236), Color(hex: 0x07080D)], startPoint: .top, endPoint: .bottom)
            }

            if let clock {
                VStack {
                    HStack(alignment: .top) {
                        if showTimecode {
                            Text(TimeText.precise(clock.currentMs))
                                .font(.mono(8))
                                .foregroundStyle(.white.opacity(0.8))
                                .padding(.horizontal, Space.xs)
                                .frame(height: 22)
                                .background(Capsule().fill(Color.black.opacity(0.55)))
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                        }
                        Spacer()
                        Button {
                            clock.toggle()
                        } label: {
                            Image(systemName: clock.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Ink.lime)
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(Color(hex: 0x0A0B10).opacity(0.72)))
                                .overlay(Circle().strokeBorder(Ink.lime.opacity(0.42), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(clock.isPlaying ? "Pause demo" : "Play demo")
                    }
                    Spacer()
                }
                .padding(Space.xs)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: size.width < 140 ? 18 : 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size.width < 140 ? 18 : 22, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
        .shadow(color: .black.opacity(0.7), radius: 24, y: 14)
        .task {
            guard clock == nil, let url = DemoData.videoURL else { return }
            clock = PlayerClock(url: url)
        }
        .onDisappear {
            clock?.remove()
        }
    }
}

struct DemoCaption: View {
    let phrases: [Phrase]
    let currentMs: Int
    let styled: Bool
    let fontSize: CGFloat

    private var phrase: Phrase? {
        phrases.first { currentMs >= $0.startMs && currentMs < $0.endMs }
    }

    var body: some View {
        if let phrase {
            CenteredFlowLayout(spacing: Space.xs) {
                ForEach(phrase.words) { word in
                    let active = currentMs >= word.startMs && currentMs < word.endMs
                    Text(word.text)
                        .font(.system(size: fontSize, weight: .heavy))
                        .foregroundStyle(styled && active ? Color(hex: 0x0A0B10) : (styled ? Ink.text : Ink.muted))
                        .padding(.horizontal, styled && active ? 5 : 0)
                        .padding(.vertical, styled && active ? 1 : 0)
                        .background {
                            if styled && active {
                                RoundedRectangle(cornerRadius: 6).fill(Ink.lime)
                            }
                        }
                        .shadow(color: .black.opacity(styled ? 0.65 : 0), radius: 4, y: 1)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

struct CenteredFlowLayout: Layout {
    var spacing: CGFloat = 6

    struct Item {
        let subview: LayoutSubview
        let size: CGSize
    }

    struct Row {
        var items: [Item] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        let rows = rows(width: width, subviews: subviews)
        let height = rows.reduce(0) { $0 + $1.height } + CGFloat(max(0, rows.count - 1)) * spacing
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(width: bounds.width, subviews: subviews) {
            var x = bounds.midX - row.width / 2
            for item in row.items {
                item.subview.place(
                    at: CGPoint(x: x, y: y + (row.height - item.size.height) / 2),
                    proposal: ProposedViewSize(item.size)
                )
                x += item.size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func rows(width: CGFloat, subviews: Subviews) -> [Row] {
        var result: [Row] = []
        var row = Row()
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if row.width > 0, row.width + size.width + spacing > width {
                result.append(row)
                row = Row()
            }
            if row.width > 0 { row.width += spacing }
            row.items.append(Item(subview: subview, size: size))
            row.width += size.width
            row.height = max(row.height, size.height)
        }
        if !row.items.isEmpty { result.append(row) }
        return result
    }
}

struct ReadyView: View {
    @Environment(AppState.self) private var app
    @State private var showPicker = false
    @State private var pickerItem: PhotosPickerItem?

    private var modelLoading: Bool {
        if case .loading = app.models.warmup { return true }
        return false
    }

    var body: some View {
        ZStack {
            ScreenBackground()
            VStack(spacing: 0) {
                Spacer()

                Image(systemName: "checkmark")
                    .font(.system(size: 34, weight: .medium))
                    .foregroundStyle(Ink.lime)
                    .frame(width: 84, height: 84)
                    .background(Circle().fill(Ink.lime.opacity(0.12)))
                    .overlay(Circle().strokeBorder(Ink.lime.opacity(0.30), lineWidth: 1))
                    .shadow(color: Ink.lime.opacity(0.35), radius: 30)

                (
                    Text("You're ")
                        .font(.app(34, .semibold))
                    + Text("set").font(.serif(38)).foregroundColor(Ink.lime)
                    + Text(".").font(.app(34, .semibold))
                )
                .foregroundStyle(Ink.text)
                .padding(.top, Space.l)

                Spacer()

                VStack(spacing: Space.s) {
                    if modelLoading {
                        HStack(spacing: 8) {
                            ProgressView().tint(Ink.lime).controlSize(.small)
                            Text("Preparing the speech model")
                                .font(.app(12.5))
                                .foregroundStyle(Ink.dim)
                        }
                    }
                    Button("Choose your first clip") { showPicker = true }
                        .buttonStyle(PrimaryCapsuleStyle())
                    Button("Try a 15-second demo") {
                        Task { await app.importDemo() }
                    }
                    .font(.app(13))
                    .foregroundStyle(Ink.dim)
                }
                .disabled(modelLoading)
                .opacity(modelLoading ? 0.6 : 1)
                .animation(.easeOut(duration: 0.2), value: modelLoading)
            }
            .padding(.horizontal, Space.margin)
            .padding(.bottom, Space.m)
        }
        .photosPicker(isPresented: $showPicker, selection: $pickerItem, matching: .videos, preferredItemEncoding: .current)
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                await app.importPickerItem(item)
                pickerItem = nil
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}
