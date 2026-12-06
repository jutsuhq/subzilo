import Foundation
import AVFoundation
import UIKit

actor ProjectStore {
    static let shared = ProjectStore()

    private let fm = FileManager.default
    private let root: URL
    let projectsRoot: URL
    let modelsRoot: URL
    let downloadsRoot: URL

    init() {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Subzilo", isDirectory: true)
        root = base
        projectsRoot = base.appendingPathComponent("Projects", isDirectory: true)
        modelsRoot = base.appendingPathComponent("Models", isDirectory: true)
        downloadsRoot = base.appendingPathComponent("ModelDownloads", isDirectory: true)
        try? fm.createDirectory(at: projectsRoot, withIntermediateDirectories: true)
        try? fm.createDirectory(at: modelsRoot, withIntermediateDirectories: true)
        try? fm.createDirectory(at: downloadsRoot, withIntermediateDirectories: true)
        Self.excludeFromBackup(base)
        try? fm.contentsOfDirectory(at: projectsRoot, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix(".import-") }
            .forEach { try? fm.removeItem(at: $0) }
    }

    private static func excludeFromBackup(_ url: URL) {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutable = url
        try? mutable.setResourceValues(values)
    }

    /// `move` takes the file instead of copying it; for temporary files the app owns.
    func importClip(from url: URL, title: String, move: Bool = false) async throws -> Project {
        let asset = AVURLAsset(url: url)
        guard (try? await asset.load(.isPlayable)) == true else { throw ImportError.unreadable }
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let videoTrack = videoTracks.first else { throw ImportError.noVideo }
        _ = videoTrack
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard !audioTracks.isEmpty else { throw ImportError.noAudio }
        let duration = try await asset.load(.duration)
        let seconds = CMTimeGetSeconds(duration)
        guard seconds.isFinite, seconds > 0 else { throw ImportError.empty }
        guard seconds <= 180.05 else { throw ImportError.tooLong }

        let id = UUID()
        let staging = projectsRoot.appendingPathComponent(".import-\(id.uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            let ext = url.pathExtension.isEmpty ? "mov" : url.pathExtension.lowercased()
            let file = "source.\(ext)"
            let destination = staging.appendingPathComponent(file)
            if move {
                try fm.moveItem(at: url, to: destination)
            } else {
                try fm.copyItem(at: url, to: destination)
            }

            let project = Project(
                id: id,
                title: title,
                sourceFile: file,
                durationMs: Int((seconds * 1000).rounded()),
                phrases: [],
                style: CaptionStyle(),
                waveform: [],
                recognizedAt: nil,
                revision: 1
            )
            try Self.write(project, to: staging.appendingPathComponent("project.json"))

            let final = projectsRoot.appendingPathComponent(id.uuidString, isDirectory: true)
            try fm.moveItem(at: staging, to: final)
            Self.excludeFromBackup(final)
            _ = await ensureThumbnail(for: project)
            return project
        } catch {
            try? fm.removeItem(at: staging)
            throw error
        }
    }

    func list() async -> [ProjectSummary] {
        let dirs = (try? fm.contentsOfDirectory(at: projectsRoot, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        var result: [ProjectSummary] = []
        for dir in dirs where !dir.lastPathComponent.hasPrefix(".") {
            guard let project = try? Self.read(from: dir.appendingPathComponent("project.json")) else { continue }
            let thumb = dir.appendingPathComponent("thumb.jpg")
            result.append(
                ProjectSummary(
                    id: project.id,
                    title: project.title,
                    createdAt: project.createdAt,
                    updatedAt: project.updatedAt,
                    durationMs: project.clipDurationMs,
                    status: project.status,
                    thumbnailURL: fm.fileExists(atPath: thumb.path) ? thumb : nil
                )
            )
        }
        return result.sorted { $0.updatedAt > $1.updatedAt }
    }

    func load(id: UUID) async throws -> Project {
        try Self.read(from: projectsRoot.appendingPathComponent(id.uuidString).appendingPathComponent("project.json"))
    }

    func save(_ project: Project) async throws -> Project {
        let dir = projectsRoot.appendingPathComponent(project.id.uuidString, isDirectory: true)
        let url = dir.appendingPathComponent("project.json")
        if let existing = try? Self.read(from: url), project.revision <= existing.revision {
            return existing
        }
        var next = project
        next.updatedAt = .now
        try Self.write(next, to: url)
        return next
    }

    /// Keeps `revision`, so a rename never marks an exported project as a draft.
    func rename(id: UUID, to title: String) async throws {
        let url = projectsRoot.appendingPathComponent(id.uuidString).appendingPathComponent("project.json")
        var project = try Self.read(from: url)
        project.title = title
        project.updatedAt = .now
        try Self.write(project, to: url)
    }

    func delete(id: UUID) async throws {
        try fm.removeItem(at: projectsRoot.appendingPathComponent(id.uuidString, isDirectory: true))
    }

    func markExported(id: UUID, revision: Int) async throws -> Project {
        let url = projectsRoot.appendingPathComponent(id.uuidString).appendingPathComponent("project.json")
        var project = try Self.read(from: url)
        guard project.revision == revision else { return project }
        project.lastExportAt = .now
        project.exportedRevision = revision
        try Self.write(project, to: url)
        return project
    }

    func sourceURL(for project: Project) -> URL {
        projectsRoot
            .appendingPathComponent(project.id.uuidString, isDirectory: true)
            .appendingPathComponent(project.sourceFile)
    }

    func thumbnailURL(for id: UUID) -> URL {
        projectsRoot.appendingPathComponent(id.uuidString, isDirectory: true).appendingPathComponent("thumb.jpg")
    }

    func ensureThumbnail(for project: Project) async -> URL? {
        let url = thumbnailURL(for: project.id)
        if fm.fileExists(atPath: url.path) { return url }
        let asset = AVURLAsset(url: sourceURL(for: project))
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 360, height: 640)
        let time = CMTime(seconds: min(0.4, Double(project.durationMs) / 2000), preferredTimescale: 600)
        guard let cgImage = try? await generator.image(at: time).image,
              let data = UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.8) else { return nil }
        try? data.write(to: url, options: .atomic)
        return url
    }

    private static func read(from url: URL) throws -> Project {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let project = try decoder.decode(Project.self, from: data)
        guard project.schemaVersion == 1 else { throw ProjectError.unsupportedSchema }
        return project
    }

    private static func write(_ project: Project, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(project)
        try data.write(to: url, options: .atomic)
    }
}

enum ProjectError: LocalizedError {
    case unsupportedSchema

    var errorDescription: String? {
        switch self {
        case .unsupportedSchema: "This project was made by a newer version of Subzilo."
        }
    }
}
