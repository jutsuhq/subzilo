import StoreKit
import SwiftUI

struct ExportSheet: View {
    let project: Project
    let sourceURL: URL
    var onDone: () -> Void

    @Environment(AppState.self) private var app
    @Environment(\.requestReview) private var requestReview

    private enum Quality: String, CaseIterable, Identifiable {
        case hd = "720p"
        case full = "1080p"
        case uhd = "4K"

        var id: String { rawValue }

        var size: CGSize {
            switch self {
            case .hd: CGSize(width: 720, height: 1280)
            case .full: CaptionLayout.canvas
            case .uhd: CGSize(width: 2160, height: 3840)
            }
        }

        var megabytesPerSecond: Double {
            switch self {
            case .hd: 0.45
            case .full: 0.85
            case .uhd: 3.0
            }
        }
    }

    @State private var quality: Quality = .full
    @State private var burn = true
    @State private var srt = true
    @State private var exporting = false
    @State private var progress = 0.0
    @State private var result: ExportResult?
    @State private var exportedKey = ""
    @State private var error: String?
    @State private var saved = false
    @State private var showShare = false
    @State private var shareItems: [URL] = []
    @State private var task: Task<Void, Never>?

    private var key: String {
        "\(quality.rawValue)|\(burn)|\(srt)|\(project.revision)"
    }

    /// The last render, only while it still matches the current options and project revision.
    private var current: ExportResult? {
        exportedKey == key ? result : nil
    }

    private var estimate: Int {
        Int(Double(project.clipDurationMs) / 1000 * quality.megabytesPerSecond * 1_000_000)
    }

    var body: some View {
        ZStack {
            Color(hex: 0x0D0E14).ignoresSafeArea()
            VStack(spacing: 0) {
                Capsule()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: 38, height: 5)
                    .padding(.top, Space.xs)
                    .padding(.bottom, Space.s)

                HStack {
                    Text("Export")
                        .font(.app(21, .semibold))
                        .foregroundStyle(Ink.text)
                    Spacer()
                    IconCircle(systemName: "xmark", size: 32, label: "Close") {
                        if exporting { task?.cancel() }
                        onDone()
                    }
                }
                .padding(.bottom, Space.s)

                summary
                toggles

                HStack(spacing: Space.s) {
                    Text("Quality")
                        .font(.app(11.5))
                        .foregroundStyle(Ink.muted)
                        .frame(width: 62, alignment: .leading)
                    FlowSegmented(options: Quality.allCases, title: { $0.rawValue }, selection: $quality)
                }
                .padding(.vertical, Space.s)
                .disabled(exporting)
                .opacity(exporting ? 0.5 : 1)

                if exporting {
                    VStack(spacing: Space.xs) {
                        HStack {
                            Text("Exporting \(Int(progress * 100))%")
                                .font(.app(12, .medium))
                                .foregroundStyle(Ink.text)
                            Spacer()
                            Button("Cancel") { task?.cancel() }
                            .font(.app(12))
                            .foregroundStyle(Ink.dim)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.12))
                                Capsule().fill(Ink.lime).frame(width: geo.size.width * max(0.02, progress))
                            }
                        }
                        .frame(height: 4)
                    }
                    .padding(.top, Space.xs)
                } else if let result = current {
                    HStack(spacing: Space.xs) {
                        Image(systemName: saved ? "checkmark.circle.fill" : "doc")
                            .foregroundStyle(Ink.lime)
                        Text(saved ? "Saved to Photos" : "Ready · \(fileSize(Int(result.fileSize)))")
                            .font(.app(12, .medium))
                            .foregroundStyle(Ink.text)
                        Spacer()
                        if srt, result.srtURL != nil {
                            Button("Save SRT") {
                                shareItems = result.srtURL.map { [$0] } ?? []
                                showShare = true
                            }
                            .font(.app(11.5))
                            .foregroundStyle(Ink.lime)
                        }
                    }
                    .padding(.top, Space.xs)
                }

                if let error {
                    Text(error)
                        .font(.app(11.5))
                        .foregroundStyle(Color(hex: 0xFF7A3D))
                        .multilineTextAlignment(.center)
                        .padding(.top, Space.xs)
                }

                Spacer(minLength: 10)

                if exporting {
                    Button("Exporting…") {}
                        .buttonStyle(PrimaryCapsuleStyle())
                        .disabled(true)
                } else {
                    VStack(spacing: Space.s) {
                        Button(saved && current != nil ? "Saved" : "Save to Photos") { startExport(andSave: true) }
                            .buttonStyle(PrimaryCapsuleStyle())
                            .disabled(saved && current != nil)
                        Button { startExport(andSave: false) } label: {
                            Text("Share").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GhostCapsuleStyle())
                    }
                }
            }
            .padding(.horizontal, Space.margin)
            .padding(.bottom, Space.s)
        }
        .presentationDetents([.height(470), .large])
        .presentationDragIndicator(.hidden)
        .sheet(isPresented: $showShare) {
            ShareSheet(items: shareItems) { completed in
                if completed, let result = current {
                    app.markExported(result)
                    askForReview()
                }
            }
        }
        .interactiveDismissDisabled(exporting)
        .onDisappear {
            task?.cancel()
            if let result {
                VideoExporter.cleanup(result)
            }
        }
    }

    private var summary: some View {
        HStack(spacing: Space.s) {
            ZStack {
                LinearGradient(colors: [Color(hex: 0x1B2236), Color(hex: 0x0A0C14)], startPoint: .top, endPoint: .bottom)
                Image(systemName: "play.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .frame(width: 48, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(project.title)
                    .font(.app(13, .semibold))
                    .foregroundStyle(Ink.text)
                    .lineLimit(1)
                MonoLabel(text: TimeText.short(project.clipDurationMs))
            }
            Spacer()
            Text(current.map { fileSize(Int($0.fileSize)) } ?? "≈ " + fileSize(estimate))
                .font(.mono(10))
                .foregroundStyle(Ink.lime)
        }
        .padding(Space.s)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    private var toggles: some View {
        VStack(spacing: 0) {
            toggleRow("Captions on video", $burn)
            toggleRow("SRT file", $srt)
        }
        .disabled(exporting)
    }

    private func toggleRow(_ title: String, _ binding: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(.app(12.5, .medium))
                .foregroundStyle(Ink.text)
            Spacer()
            Toggle("", isOn: binding)
                .labelsHidden()
                .tint(Ink.lime)
        }
        .padding(.vertical, Space.s)
        .overlay(alignment: .bottom) { Divider().overlay(Color.white.opacity(0.06)) }
    }

    private func startExport(andSave: Bool) {
        guard !exporting else { return }
        if let current {
            if andSave { save(current) } else { share(current) }
            return
        }
        exporting = true
        error = nil
        progress = 0
        saved = false
        let startKey = key
        let options = ExportOptions(burn: burn, srt: srt, renderSize: quality.size)
        task = Task {
            defer { exporting = false }
            do {
                let rendered = try await VideoExporter.render(
                    project: project,
                    sourceURL: sourceURL,
                    options: options
                ) { value in
                    Task { @MainActor in self.progress = value }
                }
                if let previous = result { VideoExporter.cleanup(previous) }
                result = rendered
                exportedKey = startKey
                guard startKey == key else { return }
                if andSave { save(rendered) } else { share(rendered) }
            } catch ExportError.cancelled {
                progress = 0
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func save(_ rendered: ExportResult) {
        Task {
            do {
                try await MediaSaver.saveVideo(rendered.videoURL)
                saved = true
                app.markExported(rendered)
                app.toast("Saved to Photos")
                askForReview()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    /// Once per app version, right after the user got a finished video. StoreKit still decides whether to show it.
    private func askForReview() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let key = "subzilo.reviewRequestedVersion"
        guard UserDefaults.standard.string(forKey: key) != version else { return }
        UserDefaults.standard.set(version, forKey: key)
        Task {
            // Lets the share sheet or the toast settle first, or the prompt can be dropped.
            try? await Task.sleep(for: .seconds(1))
            requestReview()
        }
    }

    private func share(_ rendered: ExportResult) {
        shareItems = [rendered.videoURL] + (rendered.srtURL.map { [$0] } ?? [])
        showShare = true
    }
}
