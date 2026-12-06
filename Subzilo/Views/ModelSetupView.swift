import SwiftUI

struct ModelSetupView: View {
    @Environment(AppState.self) private var app
    @State private var didInstall = false
    @State private var freeBytes: Int64?
    @State private var showRemove = false

    private var store: ModelStore { app.models }
    private var phase: ModelStore.Phase { store.phase }
    private var isBusy: Bool {
        switch phase {
        case .downloading, .paused, .verifying, .failed: true
        default: false
        }
    }

    var body: some View {
        ZStack {
            ScreenBackground()
            VStack(spacing: 0) {
                FlowHeader(
                    active: isBusy ? 4 : 3,
                    onBack: { app.pop() },
                    trailing: nil,
                    onTrailing: nil
                )
                ScrollView {
                    if isBusy {
                        downloadContent
                    } else if phase == .ready {
                        installedContent
                    } else {
                        setupContent
                    }
                }
                .scrollIndicators(.hidden)

                bottomBar
            }
            .padding(.horizontal, Space.margin)
            .padding(.bottom, Space.m)
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await updateStorage()
        }
        .onChange(of: phase) { _, newValue in
            if newValue == .ready, didInstall {
                didInstall = false
                app.modelBecameReady()
            }
        }
        .confirmationDialog("Remove the speech model?", isPresented: $showRemove, titleVisibility: .visible) {
            Button("Remove model", role: .destructive) {
                store.remove()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Captions will need the model again.")
        }
    }

    private var setupContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            (
                Text("One download.\nThen it's ")
                    .font(.app(33, .semibold))
                + Text("yours").font(.serif(37)).foregroundColor(Ink.lime)
                + Text(".").font(.app(33, .semibold))
            )
            .tracking(-1.1)
            .foregroundStyle(Ink.text)
            .padding(.top, Space.l)

            Text("Captions are made on this iPhone with a speech model.")
                .font(.app(14))
                .foregroundStyle(Ink.muted)
                .lineSpacing(3)
                .padding(.top, Space.s)

            modelCard
                .padding(.top, Space.m)

            // The iOS 26+ toggle draws past its layout frame; without the inset the scroll view clips it.
            Group {
                settingsRow
                    .padding(.top, Space.xxs)
                storageRow
            }
            .padding(.horizontal, Space.xxs)
        }
    }

    private var modelCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: Space.s) {
                Image(systemName: "waveform")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Ink.lime)
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Ink.lime.opacity(0.12)))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Ink.lime.opacity(0.22), lineWidth: 1))

                VStack(alignment: .leading, spacing: 3) {
                    Text("Speech model")
                        .font(.app(14, .semibold))
                        .foregroundStyle(Ink.text)
                    MonoLabel(text: "99 languages")
                }
                Spacer()
                Text(store.sizeText)
                    .font(.mono(11))
                    .foregroundStyle(Ink.lime)
            }

            HStack(spacing: 3) {
                ForEach(store.manifest.variants) { variant in
                    Button {
                        store.select(variant.id)
                    } label: {
                        VStack(spacing: 1) {
                            Text(variant.title)
                                .font(.app(10.5, store.variantID == variant.id ? .semibold : .regular))
                            Text(fileSize(variant.bytes))
                                .font(.mono(8))
                                .opacity(0.7)
                        }
                        .foregroundStyle(store.variantID == variant.id ? Color(hex: 0x0A0B10) : Ink.dim)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background {
                            if store.variantID == variant.id {
                                Capsule().fill(Ink.text)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Capsule().fill(Color.white.opacity(0.06)))
            .padding(.top, Space.s)
        }
        .padding(Space.s)
        .glassCard(24)
    }

    private var settingsRow: some View {
        HStack(spacing: Space.s) {
            Text("Download on Wi-Fi only")
                .font(.app(12.5, .medium))
                .foregroundStyle(Ink.text)
            Spacer()
            Toggle("", isOn: Binding(
                get: { store.wifiOnly },
                set: { store.wifiOnly = $0 }
            ))
            .labelsHidden()
            .tint(Ink.lime)
        }
        .padding(.vertical, Space.s)
        .overlay(alignment: .bottom) { Divider().overlay(Color.white.opacity(0.06)) }
    }

    private var storageRow: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack {
                Text(freeBytes.map { "\(fileSize(Int($0))) free" } ?? "Checking storage…")
                    .font(.app(12.5, .medium))
                    .foregroundStyle(Ink.text)
                Spacer()
                Text("Needs \(fileSize(neededBytes))")
                    .font(.mono(8.5))
                    .foregroundStyle(Ink.dim)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule().fill(Ink.lime).frame(width: geo.size.width * storageShare)
                }
            }
            .frame(height: 3)
        }
        .padding(.vertical, Space.s)
    }

    private var neededBytes: Int { (store.variant?.bytes ?? 0) * 2 + 20_000_000 }

    private var storageShare: Double {
        guard let freeBytes, freeBytes > 0 else { return 0 }
        return min(1, Double(neededBytes) / Double(freeBytes))
    }

    private var downloadContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(downloadTitle)
                .font(.app(33, .semibold))
                .tracking(-1.1)
                .foregroundStyle(Ink.text)
                .padding(.top, Space.l)

            Text(downloadSubtitle)
                .font(.app(14))
                .foregroundStyle(isFailed ? Color(hex: 0xFF7A3D) : Ink.muted)
                .lineSpacing(3)
                .padding(.top, Space.s)

            progressCard
                .padding(.top, Space.l)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var isFailed: Bool {
        if case .failed = phase { return true }
        return false
    }

    private var downloadTitle: String {
        switch phase {
        case .verifying: "Checking files"
        case .paused: "Paused"
        case .failed: "Download failed"
        default: "Downloading"
        }
    }

    private var downloadSubtitle: String {
        switch phase {
        case .verifying: "A few seconds."
        case .paused: "Resumes where it stopped."
        case .failed(let message): message
        default: "Keep Subzilo open until it finishes."
        }
    }

    @ViewBuilder
    private var progressCard: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if phase == .verifying {
                HStack(spacing: Space.s) {
                    ProgressView().tint(Ink.lime)
                    Text("Checking \(store.sizeText)")
                        .font(.app(14, .medium))
                        .foregroundStyle(Ink.text)
                    Spacer()
                }
                .frame(height: 46)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(Int(store.progress * 100))%")
                        .font(.app(38, .semibold))
                        .tracking(-1)
                        .foregroundStyle(Ink.text)
                        .contentTransition(.numericText())
                    Spacer()
                    if phase == .downloading, let etaText {
                        Text(etaText)
                            .font(.app(14, .medium))
                            .foregroundStyle(Ink.lime)
                    }
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12))
                        Capsule()
                            .fill(phase == .downloading ? Ink.lime : Ink.dim)
                            .frame(width: geo.size.width * max(0.02, store.progress))
                            .animation(.linear(duration: 0.25), value: store.progress)
                    }
                }
                .frame(height: 6)
                HStack {
                    Text("\(fileSize(store.downloadedBytes)) of \(store.sizeText)")
                    Spacer()
                    if phase == .downloading, store.speed > 50_000 {
                        Text(speedText(store.speed))
                    }
                }
                .font(.mono(10))
                .foregroundStyle(Ink.dim)
            }
        }
        .padding(Space.m)
        .glassCard(24)
    }

    private var etaText: String? {
        guard store.speed > 50_000 else { return nil }
        let remaining = max(0, store.totalBytes - store.downloadedBytes)
        let seconds = Int(Double(remaining) / store.speed)
        if seconds < 60 { return "under a minute left" }
        return "\(Int((Double(seconds) / 60).rounded(.up))) min left"
    }

    private var installedContent: some View {
        VStack(spacing: 0) {
            Image(systemName: "checkmark")
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(Ink.lime)
                .frame(width: 78, height: 78)
                .background(Circle().fill(Ink.lime.opacity(0.12)))
                .overlay(Circle().strokeBorder(Ink.lime.opacity(0.3), lineWidth: 1))
                .shadow(color: Ink.lime.opacity(0.3), radius: 26)
                .padding(.top, Space.xl)

            Text("Model installed")
                .font(.app(28, .semibold))
                .foregroundStyle(Ink.text)
                .padding(.top, Space.l)

            Text(store.sizeText)
                .font(.app(13))
                .foregroundStyle(Ink.muted)
                .padding(.top, Space.xxs)

            Spacer()
        }
    }

    @ViewBuilder
    private var bottomBar: some View {
        VStack(spacing: Space.xs) {
            switch phase {
            case .downloading:
                Button("Pause download") { store.pause() }
                    .buttonStyle(GhostCapsuleStyle())
                    .frame(maxWidth: .infinity)
            case .paused:
                Button("Resume download") {
                    didInstall = true
                    store.resume()
                }
                    .buttonStyle(PrimaryCapsuleStyle())
                Button("Set up later") { app.skipSetup() }
                    .font(.app(13))
                    .foregroundStyle(Ink.dim)
            case .verifying:
                Button("Checking files…") {}
                    .buttonStyle(GhostCapsuleStyle())
                    .frame(maxWidth: .infinity)
                    .disabled(true)
            case .failed:
                Button("Retry") {
                    didInstall = true
                    store.install()
                }
                    .buttonStyle(PrimaryCapsuleStyle())
                Button("Set up later") { app.skipSetup() }
                    .font(.app(13))
                    .foregroundStyle(Ink.dim)
            case .ready:
                Button("Continue") {
                    if app.pendingProjectID != nil || !app.onboardingCompleted {
                        app.modelBecameReady()
                    } else {
                        app.pop()
                    }
                }
                .buttonStyle(PrimaryCapsuleStyle())
                Button("Remove model") { showRemove = true }
                    .font(.app(12))
                    .foregroundStyle(Ink.dim)
            default:
                Button("Download \(store.sizeText)") {
                    didInstall = true
                    store.install()
                }
                .buttonStyle(PrimaryCapsuleStyle())
                Button("Set up later") { app.skipSetup() }
                    .font(.app(13))
                    .foregroundStyle(Ink.dim)
            }
        }
        .padding(.top, Space.s)
    }

    private func updateStorage() async {
        let values = try? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        freeBytes = values?.volumeAvailableCapacityForImportantUsage
    }
}
