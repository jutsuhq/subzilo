import Foundation
import SwiftUI
import Observation
import PhotosUI

@MainActor
@Observable
final class AppState {
    enum Route: Hashable {
        case modelSetup
        case settings
        case transcribing
        case editor(UUID)
        case ready
    }

    enum Root {
        case onboarding
        case home
    }

    enum Stage {
        /// The model is still compiling for this device; only happens on the first load.
        case loadingModel
        case preparing
        case transcribing
        case layout
    }

    struct Operation {
        var projectID: UUID
        var durationMs: Int
        var stage: Stage = .preparing
        var progress: Double = 0
    }

    struct AlertMessage: Identifiable {
        let id = UUID()
        var title: String
        var message: String
    }

    var root: Root
    var path: [Route] = []
    var projects: [ProjectSummary] = []
    var current: Project?
    var operation: Operation?
    var alert: AlertMessage?
    var toast: String?
    var onboardingCompleted: Bool
    var pendingProjectID: UUID?
    var importing = false

    let store = ProjectStore.shared
    let models = ModelStore()
    let engine = SpeechEngine.shared

    private var transcribeTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    private var operationToken = UUID()
    private var editGeneration = 0

    init() {
        let done = UserDefaults.standard.bool(forKey: "subzilo.onboardingCompleted")
        onboardingCompleted = done
        root = done ? .home : .onboarding
    }

    func start() async {
        await reload()
        #if DEBUG
        await runDebugArguments()
        #endif
    }

    #if DEBUG
    /// Launch arguments used for screenshots and automated runs on the simulator.
    private func runDebugArguments() async {
        if let screen = debugScreen {
            await seedDebug(screen)
        }
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-autodownload") {
            models.select("lite")
            models.install()
        }
        if args.contains("-autotranscribe") {
            Task { await debugTranscribe(export: args.contains("-autoexport")) }
        }
        // Holds Home in a warm-up state for screenshots, after the real load has settled.
        if let index = args.firstIndex(of: "-warmup"), index + 1 < args.count {
            while models.warmup != .ready && models.warmup != .failed {
                try? await Task.sleep(for: .milliseconds(200))
            }
            switch args[index + 1] {
            case "first": models.debugSetWarmup(.loading(firstBuild: true))
            case "failed": models.debugSetWarmup(.failed)
            default: models.debugSetWarmup(.loading(firstBuild: false))
            }
        }
        if args.contains("-exportonly") {
            Task { await debugExportOnly() }
        }
        // The simulator reads host paths directly, which skips the Photos picker.
        if let index = args.firstIndex(of: "-importfile"), index + 1 < args.count {
            onboardingCompleted = true
            root = .home
            path = []
            await importPicked(URL(fileURLWithPath: args[index + 1]))
        }
    }

    private func debugExportOnly() async {
        onboardingCompleted = true
        root = .home
        path = []
        guard let project = await seedDemoProject() else { print("Subzilo debug: no project"); return }
        let source = await store.sourceURL(for: project)
        let args = ProcessInfo.processInfo.arguments
        let options = ExportOptions(
            burn: !args.contains("-burnoff"),
            srt: true,
            renderSize: args.contains("-export720") ? CGSize(width: 720, height: 1280) : CaptionLayout.canvas
        )
        do {
            let result = try await VideoExporter.render(project: project, sourceURL: source, options: options) { _ in }
            print("Subzilo debug: export ok \(result.videoURL.path) \(result.fileSize)")
        } catch {
            print("Subzilo debug: export failed \(error)")
        }
    }

    private func debugTranscribe(export: Bool) async {
        onboardingCompleted = true
        root = .home
        if models.phase != .ready {
            models.select("lite")
            models.install()
            while models.phase != .ready {
                if case .failed = models.phase { break }
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        guard let folder = models.installedFolder, let project = await seedDemoProject() else {
            print("Subzilo debug: no model or project")
            return
        }
        do {
            let source = await store.sourceURL(for: project)
            let start = Date()
            let transcript = try await engine.transcribe(
                clipURL: source,
                durationMs: project.durationMs,
                folder: folder,
                language: models.speechLanguage
            ) { _ in }
            var updated = project
            updated.phrases = transcript.phrases
            updated.language = transcript.language
            updated.waveform = transcript.waveform
            updated.recognizedAt = .now
            updated.revision += 1
            let saved = try await store.save(updated)
            current = saved
            path = [.editor(saved.id)]
            print("Subzilo debug: transcribed \(transcript.phrases.count) phrases in \(Date().timeIntervalSince(start))s")
            if export {
                let result = try await VideoExporter.render(
                    project: saved,
                    sourceURL: source,
                    options: ExportOptions(burn: true, srt: true, renderSize: CaptionLayout.canvas)
                ) { _ in }
                print("Subzilo debug: exported \(result.videoURL.path) \(result.fileSize) bytes")
            }
        } catch {
            print("Subzilo debug: failed \(error)")
            alert = AlertMessage(title: "Debug transcription failed", message: error.localizedDescription)
        }
    }

    private var debugScreen: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-screen"), index + 1 < args.count else { return nil }
        return args[index + 1]
    }

    private func seedDebug(_ screen: String) async {
        if screen == "onboarding" {
            onboardingCompleted = false
            UserDefaults.standard.set(false, forKey: "subzilo.onboardingCompleted")
            root = .onboarding
            return
        }
        onboardingCompleted = true
        UserDefaults.standard.set(true, forKey: "subzilo.onboardingCompleted")
        root = .home
        switch screen {
        case "model":
            path = [.modelSetup]
        case "ready":
            path = [.ready]
        case "settings":
            _ = await seedDemoProject()
            path = [.settings]
        case "home":
            _ = await seedDemoProject()
            path = []
        case "editor":
            if let project = await seedDemoProject() {
                current = project
                path = [.editor(project.id)]
            }
        default:
            path = []
        }
    }

    private func seedDemoProject() async -> Project? {
        if let existing = projects.first(where: { $0.title == "Subzilo demo" }),
           let project = try? await store.load(id: existing.id) {
            return project
        }
        guard let url = DemoData.videoURL, let demo = DemoData.transcript() else { return nil }
        guard var project = try? await store.importClip(from: url, title: "Subzilo demo") else { return nil }
        project.phrases = demo.phrases
        project.language = demo.language
        project.waveform = (0..<256).map { index in
            Float(abs(sin(Double(index) * 0.31)) * 0.75 + 0.08)
        }
        project.recognizedAt = .now
        project.revision += 1
        let saved = (try? await store.save(project)) ?? project
        await reload()
        return saved
    }
    #endif

    /// Back buttons can fire twice before the stack updates; a bare `removeLast()` would crash.
    func pop() {
        guard !path.isEmpty else { return }
        path.removeLast()
    }

    func push(_ route: Route) {
        guard path.last != route else { return }
        path.append(route)
    }

    func reload() async {
        projects = await store.list()
        let missing = projects.filter { $0.thumbnailURL == nil }
        guard !missing.isEmpty else { return }
        for summary in missing {
            if let project = try? await store.load(id: summary.id) {
                _ = await store.ensureThumbnail(for: project)
            }
        }
        projects = await store.list()
    }

    func importPicked(_ url: URL, title: String? = nil, move: Bool = false) async {
        do {
            let name = title ?? url.deletingPathExtension().lastPathComponent
            let project = try await store.importClip(from: url, title: name, move: move)
            await reload()
            pendingProjectID = project.id
            if models.phase == .ready {
                startTranscription(project: project)
            } else {
                path = [.modelSetup]
            }
        } catch {
            alert = AlertMessage(title: "Import failed", message: error.localizedDescription)
        }
    }

    /// Copying from Photos can take seconds (or longer for iCloud videos), so `importing` drives a visible overlay.
    func importPickerItem(_ item: PhotosPickerItem) async {
        importing = true
        defer { importing = false }
        let clip: ClipTransferable?
        do {
            clip = try await item.loadTransferable(type: ClipTransferable.self)
        } catch {
            alert = AlertMessage(title: "Import failed", message: error.localizedDescription)
            return
        }
        guard let clip else {
            alert = AlertMessage(title: "Import failed", message: "This video couldn’t be read.")
            return
        }
        await importPicked(clip.url, move: true)
        try? FileManager.default.removeItem(at: clip.url.deletingLastPathComponent())
    }

    func importDemo() async {
        guard let url = DemoData.videoURL else {
            alert = AlertMessage(title: "Demo missing", message: "The demo clip is not in the bundle.")
            return
        }
        await importPicked(url, title: "Subzilo demo")
    }

    func startTranscription(project: Project) {
        guard let folder = models.installedFolder else {
            pendingProjectID = project.id
            path = [.modelSetup]
            return
        }
        pendingProjectID = project.id
        let token = UUID()
        operationToken = token
        operation = Operation(projectID: project.id, durationMs: project.durationMs)
        path = [.transcribing]
        let previous = transcribeTask
        previous?.cancel()
        let language = models.speechLanguage
        transcribeTask = Task { [weak self] in
            // The engine runs one transcription at a time; let a cancelled run unwind first.
            await previous?.value
            guard let self else { return }
            do {
                let source = await self.store.sourceURL(for: project)
                if await !self.engine.isLoaded(folder: folder), self.operationToken == token {
                    self.operation?.stage = .loadingModel
                }
                let transcript = try await self.engine.transcribe(
                    clipURL: source,
                    durationMs: project.durationMs,
                    folder: folder,
                    language: language
                ) { value in
                    Task { @MainActor in
                        guard self.operationToken == token else { return }
                        self.operation?.progress = value
                        self.operation?.stage = value < 0.14 ? .preparing : (value < 0.94 ? .transcribing : .layout)
                    }
                }
                guard self.operationToken == token else { return }
                var updated = project
                updated.phrases = transcript.phrases
                updated.language = transcript.language
                updated.waveform = transcript.waveform
                updated.recognizedAt = .now
                updated.revision += 1
                let saved = try await self.store.save(updated)
                guard self.operationToken == token else { return }
                await self.reload()
                self.current = saved
                self.operation = nil
                self.pendingProjectID = nil
                self.path = [.editor(saved.id)]
            } catch {
                guard self.operationToken == token else { return }
                self.operation = nil
                self.path = []
                self.alert = AlertMessage(title: "Couldn’t transcribe", message: error.localizedDescription)
            }
        }
    }

    func cancelTranscription() {
        operationToken = UUID()
        transcribeTask?.cancel()
        transcribeTask = nil
        operation = nil
        pendingProjectID = nil
        path = []
    }

    func modelBecameReady() {
        let wasOnboarding = !onboardingCompleted
        onboardingCompleted = true
        UserDefaults.standard.set(true, forKey: "subzilo.onboardingCompleted")
        if wasOnboarding || pendingProjectID != nil {
            root = .home
            if let id = pendingProjectID {
                Task {
                    if let project = try? await store.load(id: id) {
                        startTranscription(project: project)
                    }
                }
            } else {
                path = [.ready]
            }
        }
    }

    func skipSetup() {
        onboardingCompleted = true
        UserDefaults.standard.set(true, forKey: "subzilo.onboardingCompleted")
        root = .home
        pendingProjectID = nil
        path = []
    }

    func renameProject(id: UUID, to title: String) async {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try await store.rename(id: id, to: trimmed)
        } catch {
            alert = AlertMessage(title: "Rename failed", message: error.localizedDescription)
        }
        await reload()
    }

    func deleteProject(id: UUID) async {
        do {
            try await store.delete(id: id)
        } catch {
            alert = AlertMessage(title: "Delete failed", message: error.localizedDescription)
        }
        if pendingProjectID == id { pendingProjectID = nil }
        await reload()
    }

    func openProject(id: UUID) async {
        do {
            let project = try await store.load(id: id)
            if project.hasTranscript {
                current = project
                path = [.editor(id)]
            } else if models.phase == .ready {
                startTranscription(project: project)
            } else {
                pendingProjectID = id
                path = [.modelSetup]
            }
        } catch {
            alert = AlertMessage(title: "Project unavailable", message: error.localizedDescription)
        }
    }

    func mutate(_ change: (inout Project) -> Void) {
        guard let before = current else { return }
        var project = before
        change(&project)
        // Every path that removes pieces goes through here; an empty clip can't play or export.
        if project.keptRanges.isEmpty, !before.keptRanges.isEmpty { return }
        project.remapTexts(from: before)
        project.revision += 1
        current = project
        editGeneration += 1
        let generation = editGeneration
        let snapshot = project
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled, let self else { return }
            do {
                let saved = try await self.store.save(snapshot)
                if self.editGeneration == generation {
                    self.current = saved
                    await self.reload()
                }
            } catch {
                self.alert = AlertMessage(title: "Couldn’t save", message: error.localizedDescription)
            }
        }
    }

    func saveNow() {
        saveTask?.cancel()
        guard let project = current else { return }
        Task { [weak self] in
            do {
                _ = try await self?.store.save(project)
            } catch {
                self?.alert = AlertMessage(title: "Couldn’t save", message: error.localizedDescription)
            }
        }
    }

    func markExported(_ result: ExportResult) {
        Task { [weak self] in
            guard let self else { return }
            if let saved = try? await self.store.markExported(id: result.projectID, revision: result.revision) {
                if self.current?.id == saved.id { self.current = saved }
                await self.reload()
            }
        }
    }

    func toast(_ text: String) {
        toast = text
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if self?.toast == text { self?.toast = nil }
        }
    }
}
