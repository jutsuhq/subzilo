import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var app
    @State private var showRemove = false
    @State private var cacheBytes: Int?

    private var store: ModelStore { app.models }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        ZStack {
            ScreenBackground()
            VStack(spacing: 0) {
                header
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.l) {
                        Text("Settings")
                            .font(.app(33, .semibold))
                            .tracking(-1.1)
                            .foregroundStyle(Ink.text)

                        section("Transcription") {
                            modelRow
                            SettingsDivider()
                            variantRow
                            SettingsDivider()
                            languageRow
                            SettingsDivider()
                            wifiRow
                        } footer: {
                            Text("Turbo is more accurate. Lite is faster on older iPhones.")
                        }

                        section("Storage") {
                            cacheRow
                        } footer: {
                            Text("Projects are kept.")
                        }

                        section("About") {
                            linkRow(icon: "star", title: "Rate Subzilo", url: Links.review)
                            SettingsDivider()
                            linkRow(icon: "envelope", title: "Contact support", url: Links.support)
                            SettingsDivider()
                            linkRow(icon: "hand.raised", title: "Privacy policy", url: Links.privacy)
                            SettingsDivider()
                            linkRow(icon: "doc.text", title: "Terms of use", url: Links.terms)
                            SettingsDivider()
                            SettingsRow(icon: "info.circle", title: "Version") {
                                Text(version).foregroundStyle(Ink.muted)
                            }
                        } footer: {
                            EmptyView()
                        }

                    }
                    .padding(.top, Space.s)
                    .padding(.bottom, Space.xl)
                }
                .scrollIndicators(.hidden)
            }
            .padding(.horizontal, Space.margin)
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { cacheBytes = AppCache.size() }
        .confirmationDialog("Remove the speech model?", isPresented: $showRemove, titleVisibility: .visible) {
            Button("Remove model", role: .destructive) { store.remove() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This frees \(store.sizeText). Captions need the model, so you'll download it again before the next clip.")
        }
    }

    private var header: some View {
        HStack {
            IconCircle(systemName: "chevron.left", label: "Back") {
                app.pop()
            }
            Spacer()
        }
        .frame(height: 44)
    }

    private var modelRow: some View {
        SettingsRow(icon: "waveform", title: "Speech model") {
            switch store.phase {
            case .ready:
                Text(store.sizeText).foregroundStyle(Ink.muted)
                Button("Remove") { showRemove = true }
                    .font(.app(15, .medium))
                    .foregroundStyle(Color(hex: 0xFF6B5E))
            case .downloading, .paused, .verifying:
                Button("\(Int(store.progress * 100))%") { app.push(.modelSetup) }
                    .foregroundStyle(Ink.lime)
            default:
                Button("Download") { app.push(.modelSetup) }
                    .font(.app(15, .semibold))
                    .foregroundStyle(Ink.lime)
            }
        }
    }

    private var cacheRow: some View {
        SettingsRow(icon: "internaldrive", title: "Cache") {
            Text(cacheBytes.map { fileSize($0) } ?? "…").foregroundStyle(Ink.muted)
            Button("Clear") {
                AppCache.clear()
                cacheBytes = AppCache.size()
            }
            .font(.app(15, .medium))
            .foregroundStyle(Ink.lime)
            .disabled(!canClearCache)
            .opacity(canClearCache ? 1 : 0.4)
        }
    }

    /// URLSession keeps partial model downloads and their resume data in tmp.
    private var canClearCache: Bool {
        let downloading = [.downloading, .paused, .verifying].contains(store.phase)
        return app.operation == nil && !downloading && (cacheBytes ?? 0) > 0
    }

    private func linkRow(icon: String, title: String, url: URL) -> some View {
        Link(destination: url) {
            SettingsRow(icon: icon, title: title) {
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Ink.dim)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var variantRow: some View {
        SettingsRow(icon: "speedometer", title: "Quality") {
            FlowSegmented(
                options: store.manifest.variants.map(\.id),
                title: { id in store.manifest.variants.first { $0.id == id }?.title ?? id },
                selection: Binding(get: { store.variantID }, set: { store.select($0) })
            )
            .frame(width: 150)
        }
    }

    private var languageRow: some View {
        SettingsRow(icon: "globe", title: "Language") {
            Picker("Language", selection: Binding(get: { store.speechLanguage }, set: { store.speechLanguage = $0 })) {
                ForEach(store.speechLanguages) { language in
                    Text(language.title).tag(language)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(Ink.muted)
            .fixedSize()
        }
    }

    private var wifiRow: some View {
        SettingsRow(icon: "wifi", title: "Download on Wi-Fi only") {
            Toggle("", isOn: Binding(get: { store.wifiOnly }, set: { store.wifiOnly = $0 }))
                .labelsHidden()
                .tint(Ink.lime)
        }
    }

    private func section<Rows: View, Footer: View>(
        _ title: String,
        @ViewBuilder rows: () -> Rows,
        @ViewBuilder footer: () -> Footer
    ) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(title)
                .font(.app(13, .medium))
                .foregroundStyle(Ink.muted)
                .padding(.horizontal, Space.m)
            VStack(spacing: 0, content: rows)
                .glassCard(20)
            footer()
                .font(.app(12))
                .foregroundStyle(Ink.dim)
                .lineSpacing(2)
                .padding(.horizontal, Space.m)
        }
    }
}

private struct SettingsRow<Trailing: View>: View {
    let icon: String
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: Space.s) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Ink.lime)
                .frame(width: 24)
            Text(title)
                .foregroundStyle(Ink.text)
            Spacer(minLength: Space.s)
            trailing()
        }
        .font(.app(15))
        .padding(.horizontal, Space.m)
        .frame(minHeight: 52)
    }
}

private struct SettingsDivider: View {
    var body: some View {
        Divider()
            .overlay(Ink.line)
            .padding(.leading, Space.m + 24 + Space.s)
    }
}

private enum Links {
    static let review = URL(string: "https://apps.apple.com/app/id6843301688?action=write-review")!
    static let support = URL(string: "mailto:support@getnexis.app?subject=Subzilo")!
    static let privacy = URL(string: "https://getnexis.app/apps/subzilo/privacy")!
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
}
