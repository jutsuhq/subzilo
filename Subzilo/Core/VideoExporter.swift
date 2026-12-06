import Foundation
import AVFoundation
import UIKit
import Photos

struct ExportOptions: Sendable {
    var burn: Bool = true
    var srt: Bool = true
    var renderSize: CGSize = CaptionLayout.canvas
}

struct ExportResult: Sendable {
    let projectID: UUID
    let videoURL: URL
    let srtURL: URL?
    let revision: Int
    let fileSize: Int64
}

enum ExportError: LocalizedError {
    case noVideo
    case presetUnavailable
    case exportFailed(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .noVideo: "The clip has no video track."
        case .presetUnavailable: "This quality is not available for the clip."
        case .exportFailed(let message): message
        case .cancelled: "Export cancelled."
        }
    }
}

enum VideoExporter {
    static func render(
        project: Project,
        sourceURL: URL,
        options: ExportOptions,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> ExportResult {
        let source = project
        var project = project
        project.phrases = source.trimmedPhrases()
        project.durationMs = source.clipDurationMs
        project.setSegments([ClipRange(start: 0, end: project.durationMs)])

        let asset = AVURLAsset(url: sourceURL)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let sourceVideo = videoTracks.first else { throw ExportError.noVideo }
        let assetDuration = try await asset.load(.duration)
        let sourceRanges: [CMTimeRange] = source.isTrimmed
            ? source.keptRanges.map {
                let start = CMTime(value: Int64($0.start), timescale: 1000)
                return CMTimeRange(start: start, end: CMTimeMinimum(CMTime(value: Int64($0.end), timescale: 1000), assetDuration))
            }.filter { $0.duration > .zero }
            : [CMTimeRange(start: .zero, duration: assetDuration)]

        let composition = AVMutableComposition()
        guard let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw ExportError.noVideo
        }
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        let audio = audioTracks.first.flatMap { sourceAudio in
            composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid).map { (sourceAudio, $0) }
        }
        // Kept pieces go back to back, so the exported timeline matches `Project.outputMs`.
        var duration = CMTime.zero
        for range in sourceRanges {
            try videoTrack.insertTimeRange(range, of: sourceVideo, at: duration)
            if let (sourceAudio, audioTrack) = audio {
                try audioTrack.insertTimeRange(range, of: sourceAudio, at: duration)
            }
            duration = duration + range.duration
        }

        let renderSize = options.renderSize
        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)
        videoComposition.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
        videoComposition.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
        videoComposition.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2

        let naturalSize = try await sourceVideo.load(.naturalSize)
        let preferredTransform = try await sourceVideo.load(.preferredTransform)
        let oriented = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform).standardized
        let scale = max(renderSize.width / max(1, oriented.width), renderSize.height / max(1, oriented.height))
        var transform = preferredTransform
        transform = transform.concatenating(CGAffineTransform(translationX: -oriented.minX, y: -oriented.minY))
        transform = transform.concatenating(CGAffineTransform(scaleX: scale, y: scale))
        transform = transform.concatenating(
            CGAffineTransform(
                translationX: (renderSize.width - oriented.width * scale) / 2,
                y: (renderSize.height - oriented.height * scale) / 2
            )
        )

        let timeRange = CMTimeRange(start: .zero, duration: duration)
        let texts = project.texts?.filter { !$0.isEmpty } ?? []
        let phrases = options.burn ? project.phrases : []
        if !phrases.isEmpty || !texts.isEmpty {
            // The layer transform uses top-left coordinates; Core Image works bottom-left.
            let flipIn = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: naturalSize.height)
            let flipOut = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: renderSize.height)
            let layout = CaptionLayout(phrases: phrases, style: project.style, language: project.language)
            videoComposition.instructions = [
                CaptionInstruction(
                    timeRange: timeRange,
                    trackID: videoTrack.trackID,
                    payload: CaptionRenderPayload(layout: layout, texts: texts),
                    imageTransform: flipIn.concatenating(transform).concatenating(flipOut)
                )
            ]
            videoComposition.customVideoCompositorClass = CaptionCompositor.self
        } else {
            let instruction = AVMutableVideoCompositionInstruction()
            instruction.timeRange = timeRange
            let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: videoTrack)
            layerInstruction.setTransform(transform, at: .zero)
            instruction.layerInstructions = [layerInstruction]
            videoComposition.instructions = [instruction]
        }

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SubziloExports", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let safeName = sanitize(project.title)
        let outputURL = directory.appendingPathComponent("\(safeName).mp4")

        let preset = await AVAssetExportSession.compatibility(ofExportPreset: AVAssetExportPresetHighestQuality, with: composition, outputFileType: .mp4)
            ? AVAssetExportPresetHighestQuality
            : AVAssetExportPreset1920x1080
        guard let session = AVAssetExportSession(asset: composition, presetName: preset) else {
            throw ExportError.presetUnavailable
        }
        session.outputURL = outputURL
        session.outputFileType = .mp4
        session.videoComposition = videoComposition
        session.shouldOptimizeForNetworkUse = true

        if Task.isCancelled {
            try? FileManager.default.removeItem(at: directory)
            throw ExportError.cancelled
        }
        let monitor = Task {
            while !Task.isCancelled {
                progress(Double(session.progress))
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }

        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                session.exportAsynchronously {
                    continuation.resume()
                }
            }
        } onCancel: {
            session.cancelExport()
        }
        monitor.cancel()

        switch session.status {
        case .completed:
            break
        case .cancelled:
            try? FileManager.default.removeItem(at: directory)
            throw ExportError.cancelled
        default:
            let message = session.error?.localizedDescription ?? "Export failed."
            try? FileManager.default.removeItem(at: directory)
            throw ExportError.exportFailed(message)
        }

        do {
            let outputAsset = AVURLAsset(url: outputURL)
            let outputDuration = try await outputAsset.load(.duration)
            guard CMTimeGetSeconds(outputDuration) > 0 else {
                throw ExportError.exportFailed("The exported file is empty.")
            }
            let size = (try? outputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0

            var srtURL: URL?
            if options.srt {
                let srt = SRTBuilder.make(project: project)
                let url = directory.appendingPathComponent("\(safeName).srt")
                try srt.data(using: .utf8)?.write(to: url, options: .atomic)
                srtURL = url
            }

            progress(1)
            return ExportResult(projectID: project.id, videoURL: outputURL, srtURL: srtURL, revision: project.revision, fileSize: size)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    static func cleanup(_ result: ExportResult) {
        try? FileManager.default.removeItem(at: result.videoURL.deletingLastPathComponent())
    }

    private static func sanitize(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_ "))
        let cleaned = name.unicodeScalars.filter { allowed.contains($0) }.map(String.init).joined()
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "subzilo" : String(trimmed.prefix(48))
    }
}

enum MediaSaver {
    static func saveVideo(_ url: URL) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw NSError(domain: "Subzilo.Photos", code: 1, userInfo: [NSLocalizedDescriptionKey: "Photos access was denied. The files are still available to share."])
        }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .video, fileURL: url, options: nil)
            } completionHandler: { success, error in
                if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: error ?? NSError(domain: "Subzilo.Photos", code: 2))
                }
            }
        }
    }
}
