import SwiftUI

struct TranscribingView: View {
    @Environment(AppState.self) private var app
    @State private var transcribeStart: Date?

    var body: some View {
        ZStack {
            ScreenBackground()
            VStack(spacing: 0) {
                topBar
                ScrollView {
                    VStack(spacing: 0) {
                        preview
                        title
                        steps
                    }
                }
                .scrollIndicators(.hidden)

                MonoLabel(text: "Keep Subzilo open until it finishes")
                    .padding(.top, Space.s)
            }
            .padding(.horizontal, Space.margin)
            .padding(.bottom, Space.m)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if app.operation == nil { app.path = [] }
        }
        .onChange(of: stage) { _, newValue in
            if newValue == .transcribing, transcribeStart == nil { transcribeStart = .now }
        }
    }

    private var stage: AppState.Stage { app.operation?.stage ?? .preparing }
    private var progressValue: Double { app.operation?.progress ?? 0 }

    private var thumbnailURL: URL? {
        guard let id = app.operation?.projectID else { return nil }
        return app.projects.first { $0.id == id }?.thumbnailURL
    }

    private var topBar: some View {
        HStack {
            IconCircle(systemName: "xmark", label: "Cancel") {
                app.cancelTranscription()
            }
            Spacer()
        }
        .frame(height: 44)
    }

    private var preview: some View {
        ZStack {
            ProjectThumb(url: thumbnailURL)
            Color.black.opacity(0.45)
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.18), lineWidth: 8)
                if stage == .loadingModel {
                    ProgressView()
                        .controlSize(.large)
                        .tint(Ink.lime)
                } else {
                    Circle()
                        .trim(from: 0, to: max(0.02, progressValue))
                        .stroke(Ink.lime, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.3), value: progressValue)
                    Text("\(Int(progressValue * 100))%")
                        .font(.app(26, .semibold))
                        .tracking(-0.8)
                        .foregroundStyle(Ink.text)
                        .contentTransition(.numericText())
                }
            }
            .frame(width: 112, height: 112)
        }
        .frame(width: 180, height: 320)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
        .padding(.top, Space.s)
    }

    private var title: some View {
        VStack(spacing: Space.xxs) {
            Text(stage == .loadingModel ? "Getting ready" : "Transcribing")
                .font(.app(23, .semibold))
                .foregroundStyle(Ink.text)
            Text(subtitle)
                .font(.app(13))
                .foregroundStyle(Ink.muted)
                .multilineTextAlignment(.center)
        }
        .padding(.top, Space.m)
    }

    private var subtitle: String {
        let clip = "\(TimeText.short(app.operation?.durationMs ?? 0)) clip"
        if stage == .loadingModel {
            if let folder = app.models.installedFolder, SpeechEngine.hasCompiled(folder: folder) {
                return "Loading the model"
            }
            return "Setting up the model for this iPhone. This can take a few minutes."
        }
        if let eta = etaText { return "\(clip) · \(eta)" }
        return clip
    }

    /// Progress moves from 0.15 to 0.85 across the audio windows; the rate so far predicts the rest.
    private var etaText: String? {
        guard stage == .transcribing, let transcribeStart else { return nil }
        let fraction = (progressValue - 0.15) / 0.7
        guard fraction >= 0.1 else { return nil }
        let elapsed = Date.now.timeIntervalSince(transcribeStart)
        let remaining = Int((elapsed * (1 - fraction) / fraction).rounded())
        if remaining < 10 { return "almost done" }
        if remaining < 60 { return "about \(remaining) s left" }
        return "about \(Int((Double(remaining) / 60).rounded(.up))) min left"
    }

    private var steps: some View {
        VStack(spacing: 0) {
            step(
                icon: "cpu",
                title: stage == .loadingModel ? "Setting up the model" : "Loading audio",
                state: stage == .loadingModel || stage == .preparing ? .active : .done
            )
            Divider().overlay(Color.white.opacity(0.06))
            step(
                icon: "waveform",
                title: "Finding words",
                state: stage == .transcribing ? .active : (stage == .layout ? .done : .pending)
            )
            Divider().overlay(Color.white.opacity(0.06))
            step(
                icon: "text.alignleft",
                title: "Laying out captions",
                state: stage == .layout ? .active : .pending
            )
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.xxs)
        .glassCard(24)
        .padding(.top, Space.l)
    }

    private enum StepState { case pending, active, done }

    private func step(icon: String, title: String, state: StepState) -> some View {
        HStack(spacing: Space.s) {
            Image(systemName: state == .done ? "checkmark" : icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(state == .pending ? Ink.dim : Ink.lime)
                .frame(width: 24, height: 24)
                .background(Circle().fill(state == .pending ? Color.clear : Ink.lime.opacity(0.12)))
                .overlay(Circle().strokeBorder(state == .pending ? Color.white.opacity(0.14) : Ink.lime.opacity(0.25), lineWidth: 1))
            Text(title)
                .font(.app(13, state == .active ? .medium : .regular))
                .foregroundStyle(state == .pending ? Ink.dim : Ink.text)
            Spacer()
            if state == .active {
                ProgressView().controlSize(.small).tint(Ink.dim)
            }
        }
        .padding(.vertical, Space.s)
    }
}
