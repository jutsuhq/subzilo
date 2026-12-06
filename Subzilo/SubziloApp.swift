import SwiftUI

@main
struct SubziloApp: App {
    @State private var app = AppState()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .preferredColorScheme(.dark)
                .task { await app.start() }
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active {
                        app.saveNow()
                    }
                }
                // A locked screen suspends the app and stalls long downloads and transcriptions.
                .onChange(of: app.operation != nil || app.models.phase == .downloading) { _, busy in
                    UIApplication.shared.isIdleTimerDisabled = busy
                }
        }
    }
}

struct RootView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        @Bindable var app = app
        NavigationStack(path: $app.path) {
            Group {
                if app.root == .onboarding {
                    OnboardingView()
                } else {
                    HomeView()
                }
            }
            .navigationDestination(for: AppState.Route.self) { route in
                switch route {
                case .modelSetup:
                    ModelSetupView()
                case .settings:
                    SettingsView()
                case .transcribing:
                    TranscribingView()
                case .editor(let id):
                    EditorView(projectID: id)
                case .ready:
                    ReadyView()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .background(ScreenBackground())
        .alert(item: $app.alert) { alert in
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text("OK"))
            )
        }
        .overlay(alignment: .top) {
            if let toast = app.toast {
                Text(toast)
                    .font(.app(12, .medium))
                    .foregroundStyle(Ink.text)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(Capsule().fill(Color(hex: 0x1C1E28)))
                    .overlay(Capsule().strokeBorder(Ink.line, lineWidth: 1))
                    .shadow(color: .black.opacity(0.5), radius: 16, y: 8)
                    .padding(.top, 58)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: app.toast)
        .overlay {
            if app.importing {
                ZStack {
                    Color.black.opacity(0.55).ignoresSafeArea()
                    VStack(spacing: Space.s) {
                        ProgressView().controlSize(.large).tint(Ink.lime)
                        Text("Importing video")
                            .font(.app(14, .medium))
                            .foregroundStyle(Ink.text)
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: app.importing)
    }
}
