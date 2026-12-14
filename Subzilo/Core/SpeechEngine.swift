import Foundation
import AVFoundation
import WhisperKit

enum SpeechError: LocalizedError {
    case model
    case audio
    case noSpeech

    var errorDescription: String? {
        switch self {
        case .model: "The speech model could not be loaded."
        case .audio: "The clip’s audio could not be read."
        case .noSpeech: "Speech not found in this clip."
        }
    }
}

actor SpeechEngine {
    static let shared = SpeechEngine()

    private var pipe: WhisperKit?
    private var loadedFolder: URL?
    private var loading: (folder: URL, task: Task<WhisperKit, Error>)?

    func isLoaded(folder: URL) -> Bool {
        loadedFolder == folder && pipe != nil
    }

    /// The first load on a device compiles the model for the Neural Engine, which takes minutes.
    /// Concurrent callers share one load instead of each starting their own compile.
    func prepare(folder: URL) async throws {
        if isLoaded(folder: folder) { return }
        let task: Task<WhisperKit, Error>
        if let loading, loading.folder == folder {
            task = loading.task
        } else {
            task = Task { try await Self.load(folder: folder) }
            loading = (folder, task)
        }
        defer {
            if loading?.task == task { loading = nil }
        }
        pipe = try await task.value
        loadedFolder = folder
        UserDefaults.standard.set(Self.compiledStamp(folder), forKey: Self.compiledKey)
    }

    private static let compiledKey = "subzilo.compiledModel"

    /// True once this model has loaded on this device, so the Neural Engine build is cached
    /// and a later load takes seconds instead of minutes.
    nonisolated static func hasCompiled(folder: URL) -> Bool {
        UserDefaults.standard.string(forKey: compiledKey) == compiledStamp(folder)
    }

    /// The system drops the Neural Engine cache on app and iOS updates, so a load after either is a full compile again.
    private nonisolated static func compiledStamp(_ folder: URL) -> String {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return "\(folder.lastPathComponent)|\(build)|\(ProcessInfo.processInfo.operatingSystemVersionString)"
    }

    nonisolated static func forgetCompiled() {
        UserDefaults.standard.removeObject(forKey: compiledKey)
    }

    func unload() {
        loading?.task.cancel()
        loading = nil
        pipe = nil
        loadedFolder = nil
    }

    private static func load(folder: URL) async throws -> WhisperKit {
        let config = WhisperKitConfig(
            modelFolder: folder.path,
            tokenizerFolder: folder,
            computeOptions: ModelComputeOptions(
                melCompute: .cpuAndGPU,
                audioEncoderCompute: .cpuAndNeuralEngine,
                // Not the GPU: there the decoder's weights and buffers count against the app's memory
                // limit, and loading turbo that way got the app killed during setup.
                textDecoderCompute: .cpuAndNeuralEngine
            ),
            verbose: false,
            prewarm: true,
            load: true,
            download: false
        )
        return try await WhisperKit(config)
    }

    func transcribe(
        clipURL: URL,
        durationMs: Int,
        folder: URL,
        language: SpeechLanguage,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> Transcript {
        try await prepare(folder: folder)
        guard let pipe else { throw SpeechError.model }

        // WhisperKit's path loader opens files with AVAudioFile, which rejects video containers.
        let samples = try await AudioWaveform.samples(url: clipURL)
        let waveform = AudioWaveform.peaks(samples)
        try Task.checkCancellation()
        progress(0.12)

        let options = DecodingOptions(
            verbose: false,
            task: .transcribe,
            language: language.whisperCode,
            temperature: 0,
            temperatureIncrementOnFallback: 0.2,
            temperatureFallbackCount: 5,
            sampleLength: 224,
            topK: 5,
            usePrefillPrompt: true,
            detectLanguage: language.whisperCode == nil,
            skipSpecialTokens: true,
            withoutTimestamps: false,
            wordTimestamps: true,
            suppressBlank: true,
            compressionRatioThreshold: 2.4,
            logProbThreshold: -1.0,
            firstTokenLogProbThreshold: -1.5,
            noSpeechThreshold: 0.6
        )

        let transcription = try await pipe.transcribe(
            audioArray: samples,
            decodeOptions: options,
            callback: { value in
                let totalWindows = max(1, Int(ceil(Double(value.timings.inputAudioSeconds) / 30)))
                let fraction = min(1, Double(value.windowId + 1) / Double(totalWindows))
                progress(0.15 + 0.7 * fraction)
                return nil
            }
        )

        try Task.checkCancellation()
        guard !transcription.isEmpty else { throw SpeechError.noSpeech }

        let detected = language == .auto ? transcription.first?.language ?? "en" : language.id
        let phrases = Self.buildPhrases(
            segments: transcription.flatMap(\.segments),
            durationMs: durationMs,
            language: language
        )
        guard !phrases.isEmpty else { throw SpeechError.noSpeech }

        progress(0.98)
        return Transcript(language: detected, phrases: phrases, waveform: waveform)
    }

    private static func buildPhrases(segments: [TranscriptionSegment], durationMs: Int, language: SpeechLanguage) -> [Phrase] {
        var phrases: [Phrase] = []
        var current: [Word] = []
        var lastEnd = 0

        func flush() {
            guard !current.isEmpty else { return }
            phrases.append(Phrase(words: current))
            current = []
        }

        for segment in segments {
            flush()
            let rawWords: [(String, Float, Float)]
            if let words = segment.words, !words.isEmpty {
                rawWords = words.map { ($0.word, $0.start, $0.end) }
            } else {
                let tokens = segment.text.split(whereSeparator: \.isWhitespace).map(String.init)
                guard !tokens.isEmpty else { continue }
                let span = max(0, segment.end - segment.start)
                let step = span / Float(tokens.count)
                rawWords = tokens.enumerated().map { index, token in
                    (token, segment.start + Float(index) * step, segment.start + Float(index + 1) * step)
                }
            }

            for (text, start, end) in rawWords {
                let clean = language.output(text.trimmingCharacters(in: .whitespacesAndNewlines))
                // Int(_:) traps on NaN or infinity.
                guard !clean.isEmpty, !clean.hasPrefix("<|"), start.isFinite, end.isFinite else { continue }
                var startMs = min(max(0, Int((start * 1000).rounded())), durationMs)
                var endMs = min(max(0, Int((end * 1000).rounded())), durationMs)
                if startMs < lastEnd { startMs = lastEnd }
                if endMs <= startMs { endMs = min(startMs + 40, durationMs) }
                guard endMs > startMs else { continue }

                if !current.isEmpty, startMs - lastEnd > 500 || current.count >= 6 {
                    flush()
                }

                let word = Word(text: clean, startMs: startMs, endMs: endMs)
                current.append(word)
                lastEnd = endMs
            }
        }
        flush()
        return phrases
    }
}

enum AudioWaveform {
    /// Decodes the clip's audio track to 16 kHz mono Float32, the input Whisper expects.
    static func samples(url: URL) async throws -> [Float] {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw SpeechError.audio
        }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsNonInterleaved: false,
                AVLinearPCMIsBigEndianKey: false
            ]
        )
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw SpeechError.audio }

        var samples: [Float] = []
        samples.reserveCapacity(16000 * 30)
        while let sampleBuffer = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(sampleBuffer) else { continue }
            // Copying instead of reading the data pointer: a block buffer need not be contiguous.
            let count = CMBlockBufferGetDataLength(block) / MemoryLayout<Float>.size
            guard count > 0 else { continue }
            let start = samples.count
            samples.append(contentsOf: repeatElement(0, count: count))
            let status = samples.withUnsafeMutableBufferPointer { buffer in
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: count * MemoryLayout<Float>.size, destination: buffer.baseAddress! + start)
            }
            if status != kCMBlockBufferNoErr { samples.removeLast(count) }
        }
        if reader.status == .failed { throw SpeechError.audio }
        reader.cancelReading()

        guard !samples.isEmpty else { throw SpeechError.audio }
        return samples
    }

    static func peaks(_ samples: [Float]) -> [Float] {
        let windows = 256
        let windowSize = max(1, samples.count / windows)
        var waveform: [Float] = []
        waveform.reserveCapacity(windows)
        var index = 0
        while index < samples.count {
            let end = min(index + windowSize, samples.count)
            var peak: Float = 0
            for value in samples[index..<end] {
                peak = max(peak, abs(value))
            }
            waveform.append(min(1, peak))
            index = end
        }
        return waveform
    }
}

// The pipeline is created by one load task and from then on used only inside SpeechEngine.
extension WhisperKit: @retroactive @unchecked Sendable {}
