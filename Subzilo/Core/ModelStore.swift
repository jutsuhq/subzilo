import Foundation
import Observation
import CryptoKit

struct ModelManifest: Decodable {
    let variants: [ModelVariant]
}

struct ModelVariant: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let detail: String
    let bytes: Int
    let folder: String
    let files: [ModelFile]

    /// Short label for pickers.
    var title: String { id == "turbo" ? "Turbo" : "Lite" }
}

struct ModelFile: Decodable, Hashable {
    let path: String
    let bytes: Int
    let sha256: String
    let url: String
}

enum DownloadError: Error {
    case paused(Data?)
}

@MainActor
@Observable
final class ModelStore {
    enum Phase: Equatable {
        case checking
        case notInstalled
        case downloading
        case paused
        case verifying
        case ready
        case failed(String)
    }

    enum Warmup: Equatable {
        case idle
        case loading(firstBuild: Bool)
        case ready
        case failed
    }

    private(set) var phase: Phase = .checking
    /// Whether the installed model is loaded into memory and a clip can start transcribing straight away.
    private(set) var warmup: Warmup = .idle
    private(set) var variantID: String
    private(set) var progress: Double = 0
    private(set) var downloadedBytes: Int = 0
    private(set) var speed: Double = 0
    private(set) var installedFolder: URL?
    private(set) var manifest: ModelManifest
    var wifiOnly: Bool {
        didSet { defaults.set(wifiOnly, forKey: Keys.wifiOnly) }
    }
    var speechLanguage: SpeechLanguage {
        didSet { defaults.set(speechLanguage.id, forKey: Keys.speechLanguage) }
    }

    private let fm = FileManager.default
    private let defaults = UserDefaults.standard
    private let modelsRoot: URL
    private let downloadsRoot: URL
    private var currentDownloader: FileDownloader?
    private var installTask: Task<Void, Never>?
    private var pauseRequested = false
    private var installGeneration = 0
    private var speedSampleDate: Date?
    private var speedSampleBytes: Int = 0

    private enum Keys {
        static let variant = "subzilo.modelVariant"
        static let wifiOnly = "subzilo.wifiOnly"
        static let speechLanguage = "subzilo.speechLanguage"
    }

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Subzilo", isDirectory: true)
        modelsRoot = base.appendingPathComponent("Models", isDirectory: true)
        downloadsRoot = base.appendingPathComponent("ModelDownloads", isDirectory: true)
        try? fm.createDirectory(at: modelsRoot, withIntermediateDirectories: true)
        try? fm.createDirectory(at: downloadsRoot, withIntermediateDirectories: true)
        variantID = defaults.string(forKey: Keys.variant) ?? "turbo"
        wifiOnly = defaults.object(forKey: Keys.wifiOnly) as? Bool ?? true
        speechLanguage = SpeechLanguage(id: defaults.string(forKey: Keys.speechLanguage) ?? SpeechLanguage.auto.id)
        manifest = Self.loadManifest()
        refresh()
    }

    /// Lite writes Hindi in Urdu script rather than Devanagari, so Roman Urdu would come out unconverted.
    var speechLanguages: [SpeechLanguage] {
        variantID == "lite" ? SpeechLanguage.all.filter { $0 != .romanUrdu } : SpeechLanguage.all
    }

    var variant: ModelVariant? {
        manifest.variants.first { $0.id == variantID } ?? manifest.variants.first
    }

    var totalBytes: Int { variant?.bytes ?? 0 }

    var sizeText: String {
        guard let variant else { return "—" }
        return fileSize(variant.bytes)
    }

    static func loadManifest() -> ModelManifest {
        guard let url = Bundle.main.url(forResource: "models", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let manifest = try? JSONDecoder().decode(ModelManifest.self, from: data) else {
            return ModelManifest(variants: [])
        }
        return manifest
    }

    func select(_ id: String) {
        guard phase != .downloading, phase != .verifying else { return }
        variantID = id
        defaults.set(id, forKey: Keys.variant)
        if !speechLanguages.contains(speechLanguage) { speechLanguage = .auto }
        refresh()
    }

    func refresh() {
        guard let variant else {
            phase = .notInstalled
            return
        }
        let folder = modelsRoot.appendingPathComponent(variant.id, isDirectory: true)
        if isInstalled(variant, at: folder) {
            if installedFolder != folder { warmup = .idle }
            installedFolder = folder
            phase = .ready
            progress = 1
            downloadedBytes = variant.bytes
            warmUp(folder)
        } else {
            installedFolder = nil
            warmup = .idle
            progress = 0
            downloadedBytes = 0
            if hasResumeData(variant) {
                phase = .paused
            } else {
                phase = .notInstalled
            }
        }
    }

    func install() {
        guard phase != .downloading, let variant else { return }
        pauseRequested = false
        phase = .downloading
        progress = 0
        downloadedBytes = 0
        speed = 0
        installGeneration += 1
        let generation = installGeneration
        installTask?.cancel()
        installTask = Task { [weak self] in
            await self?.runInstall(variant, generation: generation)
        }
    }

    func pause() {
        guard phase == .downloading else { return }
        pauseRequested = true
        currentDownloader?.pause()
    }

    func resume() {
        install()
    }

    func remove() {
        guard let variant else { return }
        installGeneration += 1
        installTask?.cancel()
        currentDownloader?.cancel()
        currentDownloader = nil
        cleanResumeData(variant)
        let folder = modelsRoot.appendingPathComponent(variant.id, isDirectory: true)
        try? fm.removeItem(at: folder)
        try? fm.removeItem(at: stagingURL(variant))
        Task {
            await SpeechEngine.shared.unload()
            try? FileManager.default.removeItem(at: AppCache.compiledModels)
            SpeechEngine.forgetCompiled()
        }
        installedFolder = nil
        warmup = .idle
        phase = .notInstalled
        progress = 0
        downloadedBytes = 0
    }

    private func runInstall(_ variant: ModelVariant, generation: Int) async {
        let staging = stagingURL(variant)
        let target = modelsRoot.appendingPathComponent(variant.id, isDirectory: true)
        // A newer install() or remove() owns the state once the generation moves on.
        var isCurrent: Bool { generation == installGeneration }
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            try checkFreeSpace(for: variant)
            var completed = 0
            for file in variant.files {
                try Task.checkCancellation()
                if pauseRequested { throw CancellationError() }
                let destination = staging.appendingPathComponent(file.path)
                if let size = try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize, size == file.bytes,
                   try await Self.sha256(destination) == file.sha256 {
                    completed += file.bytes
                    updateProgress(completed: completed, current: 0)
                    continue
                }
                let base = completed
                try await download(file: file, to: destination, base: base, variant: variant)
                if try await Self.sha256(destination) != file.sha256 {
                    try? fm.removeItem(at: destination)
                    try await download(file: file, to: destination, base: base, variant: variant)
                    guard try await Self.sha256(destination) == file.sha256 else {
                        throw ModelError.checksum(file.path)
                    }
                }
                completed += file.bytes
                updateProgress(completed: completed, current: 0)
            }
            guard isCurrent else { return }

            phase = .verifying
            guard isInstalled(variant, at: staging) else { throw ModelError.incomplete }
            if fm.fileExists(atPath: target.path) {
                try fm.removeItem(at: target)
            }
            try fm.moveItem(at: staging, to: target)
            cleanResumeData(variant)
            guard isCurrent else { return }
            installedFolder = target
            warmup = .idle
            downloadedBytes = variant.bytes
            progress = 1
            phase = .ready
            warmUp(target)
        } catch {
            guard isCurrent else { return }
            if pauseRequested || error is CancellationError {
                phase = pauseRequested ? .paused : .notInstalled
            } else if case DownloadError.paused = error {
                phase = .paused
            } else {
                phase = .failed(error.localizedDescription)
            }
        }
        currentDownloader = nil
    }

    private func download(file: ModelFile, to destination: URL, base: Int, variant: ModelVariant) async throws {
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let resumeURL = resumeURL(for: file, variant: variant)
        let resumeData = try? Data(contentsOf: resumeURL)
        let downloader = FileDownloader(
            file: file,
            destination: destination,
            allowCellular: !wifiOnly
        ) { [weak self] written, _ in
            Task { @MainActor in
                self?.updateProgress(completed: base, current: written)
            }
        }
        currentDownloader = downloader
        do {
            try await downloader.start(resumeData: resumeData)
            try? fm.removeItem(at: resumeURL)
        } catch DownloadError.paused(let data) {
            if let data {
                try? fm.createDirectory(at: resumeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? data.write(to: resumeURL, options: .atomic)
            }
            throw DownloadError.paused(data)
        } catch {
            // A dropped connection hands back resume data; stale or rejected data would fail every retry the same way.
            if let data = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
                try? fm.createDirectory(at: resumeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? data.write(to: resumeURL, options: .atomic)
            } else {
                try? fm.removeItem(at: resumeURL)
            }
            let code = (error as NSError).code
            if wifiOnly, (error as NSError).domain == NSURLErrorDomain,
               code == NSURLErrorNotConnectedToInternet || code == NSURLErrorNetworkConnectionLost {
                throw ModelError.noWiFi
            }
            throw error
        }
    }

    /// The download and the unpacked model both need room, plus a margin for the compiled model.
    private func checkFreeSpace(for variant: ModelVariant) throws {
        let values = try? modelsRoot.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let available = values?.volumeAvailableCapacityForImportantUsage else { return }
        let needed = Int64(variant.bytes) + 300_000_000
        if available < needed {
            throw ModelError.noSpace(needed)
        }
    }

    /// Loads the model at launch, so a picked clip starts transcribing at once. After an app or iOS
    /// update the Neural Engine build takes minutes; Home holds imports until it is done.
    func warmUp() {
        guard let installedFolder else { return }
        warmUp(installedFolder)
    }

    #if DEBUG
    func debugSetWarmup(_ state: Warmup) { warmup = state }
    #endif

    private func warmUp(_ folder: URL) {
        if case .loading = warmup { return }
        if warmup == .ready { return }
        warmup = .loading(firstBuild: !SpeechEngine.hasCompiled(folder: folder))
        let generation = installGeneration
        Task { [weak self] in
            let loaded = (try? await SpeechEngine.shared.prepare(folder: folder)) != nil
            guard let self, generation == self.installGeneration, self.installedFolder == folder else { return }
            self.warmup = loaded ? .ready : .failed
        }
    }

    private func updateProgress(completed: Int, current: Int64) {
        guard let variant else { return }
        let bytes = completed + Int(current)
        downloadedBytes = bytes
        progress = min(0.99, Double(bytes) / Double(max(1, variant.bytes)))
        let now = Date()
        if let sample = speedSampleDate {
            let dt = now.timeIntervalSince(sample)
            if dt >= 0.4 {
                let instant = max(0, Double(bytes - speedSampleBytes) / dt)
                // Files of very different sizes make single samples jumpy; average them for a stable ETA.
                speed = speed == 0 ? instant : speed * 0.8 + instant * 0.2
                speedSampleDate = now
                speedSampleBytes = bytes
            }
        } else {
            speedSampleDate = now
            speedSampleBytes = bytes
        }
    }

    private func isInstalled(_ variant: ModelVariant, at folder: URL) -> Bool {
        variant.files.allSatisfy { file in
            let url = folder.appendingPathComponent(file.path)
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? -1
            return size == file.bytes
        }
    }

    private func hasResumeData(_ variant: ModelVariant) -> Bool {
        variant.files.contains { fm.fileExists(atPath: resumeURL(for: $0, variant: variant).path) }
    }

    private func cleanResumeData(_ variant: ModelVariant) {
        for file in variant.files {
            try? fm.removeItem(at: resumeURL(for: file, variant: variant))
        }
    }

    private func stagingURL(_ variant: ModelVariant) -> URL {
        downloadsRoot.appendingPathComponent("\(variant.id)-staging", isDirectory: true)
    }

    private func resumeURL(for file: ModelFile, variant: ModelVariant) -> URL {
        let safe = "\(variant.id)_" + file.path.replacingOccurrences(of: "/", with: "_")
        return downloadsRoot.appendingPathComponent("resume", isDirectory: true).appendingPathComponent("\(safe).resume")
    }

    private nonisolated static func sha256(_ url: URL) async throws -> String {
        try await Task.detached(priority: .utility) {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            var hasher = SHA256()
            while let data = try handle.read(upToCount: 1 << 20), !data.isEmpty {
                hasher.update(data: data)
            }
            return hasher.finalize().map { String(format: "%02x", $0) }.joined()
        }.value
    }
}

enum ModelError: LocalizedError {
    case checksum(String)
    case incomplete
    case noSpace(Int64)
    case noWiFi
    case server(Int)

    var errorDescription: String? {
        switch self {
        case .checksum(let path): "The model file \(path) is damaged."
        case .incomplete: "The model download is incomplete."
        case .noSpace(let bytes): "Not enough storage. Free up \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)) and try again."
        case .noWiFi: "No Wi-Fi connection. Turn off “Download on Wi-Fi only” to use cellular."
        case .server(let status): "The download server returned an error (\(status))."
        }
    }
}

private final class FileDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let file: ModelFile
    private let destination: URL
    private let allowCellular: Bool
    private let onProgress: @Sendable (Int64, Int64) -> Void
    private var session: URLSession?
    private var task: URLSessionDownloadTask?
    private var continuation: CheckedContinuation<Void, Error>?
    private var moveError: Error?
    private var paused = false
    private var cancelled = false
    private let lock = NSLock()

    init(file: ModelFile, destination: URL, allowCellular: Bool, onProgress: @escaping @Sendable (Int64, Int64) -> Void) {
        self.file = file
        self.destination = destination
        self.allowCellular = allowCellular
        self.onProgress = onProgress
    }

    func start(resumeData: Data?) async throws {
        try await withTaskCancellationHandler {
            try await run(resumeData: resumeData)
        } onCancel: {
            cancel()
        }
    }

    private func run(resumeData: Data?) async throws {
        try await withCheckedThrowingContinuation { continuation in
            lock.lock()
            self.continuation = continuation
            lock.unlock()
            let config = URLSessionConfiguration.default
            config.allowsCellularAccess = allowCellular
            config.timeoutIntervalForRequest = 60
            config.timeoutIntervalForResource = 3600
            let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
            lock.lock()
            self.session = session
            lock.unlock()
            let task: URLSessionDownloadTask
            if let resumeData {
                task = session.downloadTask(withResumeData: resumeData)
            } else if let url = URL(string: file.url) {
                task = session.downloadTask(with: url)
            } else {
                finish(.failure(URLError(.badURL)))
                return
            }
            lock.lock()
            self.task = task
            let paused = self.paused
            let cancelled = self.cancelled
            lock.unlock()
            if cancelled {
                task.cancel()
            } else if paused {
                task.cancel(byProducingResumeData: { _ in })
            } else {
                task.resume()
            }
        }
    }

    func pause() {
        lock.lock()
        paused = true
        let task = self.task
        lock.unlock()
        task?.cancel(byProducingResumeData: { _ in })
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let task = self.task
        lock.unlock()
        task?.cancel()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        onProgress(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        if let response = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(response.statusCode) {
            moveError = ModelError.server(response.statusCode)
            return
        }
        do {
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: location, to: destination)
        } catch {
            moveError = error
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let moveError {
            finish(.failure(moveError))
            return
        }
        if let error {
            let resume = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data
            lock.lock()
            let paused = self.paused
            lock.unlock()
            if paused {
                finish(.failure(DownloadError.paused(resume)))
            } else {
                finish(.failure(error))
            }
            return
        }
        finish(.success(()))
    }

    private func finish(_ result: Result<Void, Error>) {
        lock.lock()
        let session = self.session
        let continuation = self.continuation
        self.session = nil
        self.continuation = nil
        lock.unlock()
        session?.invalidateAndCancel()
        continuation?.resume(with: result)
    }
}
