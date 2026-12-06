import Foundation
import UIKit

enum CaptionFont: String, Codable, CaseIterable, Identifiable {
    case heavy, tiktok, montserrat, poppins, bebas, anton, archivo, bangers, luckiest, marker, pacifico, elegant, rounded, condensed, serif, mono

    var id: String { rawValue }

    /// Fonts dropped from the list decode to the closest one that stayed.
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        switch raw {
        case "avenir": self = .montserrat
        case "futura": self = .bebas
        case "didot": self = .elegant
        default: self = CaptionFont(rawValue: raw) ?? .heavy
        }
    }

    var title: String {
        switch self {
        case .heavy: "Bold"
        case .tiktok: "TikTok"
        case .montserrat: "Montserrat"
        case .poppins: "Poppins"
        case .bebas: "Bebas"
        case .anton: "Anton"
        case .archivo: "Archivo"
        case .bangers: "Bangers"
        case .luckiest: "Luckiest"
        case .marker: "Marker"
        case .pacifico: "Pacifico"
        case .elegant: "Elegant"
        case .rounded: "Round"
        case .condensed: "Narrow"
        case .serif: "Serif"
        case .mono: "Mono"
        }
    }

    func uiFont(_ size: CGFloat) -> UIFont {
        switch self {
        case .heavy:
            return .systemFont(ofSize: size, weight: .heavy)
        case .tiktok:
            return named("TikTokSans-36ptExtraBold", size)
        case .montserrat:
            return named("Montserrat-Black", size)
        case .poppins:
            return named("Poppins-ExtraBold", size)
        case .bebas:
            // Bebas is caps-only with short glyphs; the bump keeps it as tall as the others at one size.
            return named("BebasNeue-Regular", size * 1.2)
        case .anton:
            return named("Anton-Regular", size)
        case .archivo:
            return named("ArchivoBlack-Regular", size)
        case .bangers:
            return named("Bangers-Regular", size * 1.1)
        case .luckiest:
            return named("LuckiestGuy-Regular", size)
        case .marker:
            return named("PermanentMarker-Regular", size)
        case .pacifico:
            return named("Pacifico-Regular", size * 0.9)
        case .elegant:
            return named("InstrumentSerif-Italic", size * 1.15)
        case .rounded:
            let base = UIFont.systemFont(ofSize: size, weight: .heavy)
            return UIFont(descriptor: base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor, size: size)
        case .condensed:
            return .systemFont(ofSize: size, weight: .black, width: .condensed)
        case .serif:
            let base = UIFont.systemFont(ofSize: size, weight: .bold)
            return UIFont(descriptor: base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor, size: size)
        case .mono:
            return .monospacedSystemFont(ofSize: size, weight: .bold)
        }
    }

    private func named(_ name: String, _ size: CGFloat) -> UIFont {
        UIFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: .heavy)
    }
}

/// How the word being spoken stands out from the rest of the line.
enum CaptionHighlight: String, Codable, CaseIterable, Identifiable {
    case none, color, box, pop, reveal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "Off"
        case .color: "Color"
        case .box: "Box"
        case .pop: "Pop"
        case .reveal: "Reveal"
        }
    }
}

enum CaptionBackground: String, Codable, CaseIterable, Identifiable {
    case none, line, block

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "None"
        case .line: "Lines"
        case .block: "Block"
        }
    }
}

enum CaptionEffect: String, Codable, CaseIterable, Identifiable {
    case none, shadow, outline, glow

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "None"
        case .shadow: "Shadow"
        case .outline: "Outline"
        case .glow: "Glow"
        }
    }
}

enum CaptionTextCase: String, Codable, CaseIterable, Identifiable {
    case original, upper, lower

    var id: String { rawValue }

    var title: String {
        switch self {
        case .original: "Aa"
        case .upper: "AA"
        case .lower: "aa"
        }
    }
}

enum CaptionPosition: String, Codable, CaseIterable, Identifiable {
    case top, center, bottom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .top: "Top"
        case .center: "Middle"
        case .bottom: "Bottom"
        }
    }
}

/// A named starting point. Picking one overwrites every style setting except the position.
enum CaptionPreset: String, Codable, CaseIterable, Identifiable {
    case karaoke, clean, boldBox, pop, type, punch, hype, neon, comic, story, minimal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .karaoke: "Karaoke"
        case .clean: "Clean"
        case .boldBox: "Bold Box"
        case .pop: "Pop"
        case .type: "Type"
        case .punch: "Punch"
        case .hype: "Hype"
        case .neon: "Neon"
        case .comic: "Comic"
        case .story: "Story"
        case .minimal: "Minimal"
        }
    }

    var style: CaptionStyle {
        var s = CaptionStyle(preset: self)
        switch self {
        case .karaoke:
            break
        case .clean:
            s.highlight = .none
        case .boldBox:
            s.highlight = .color
            s.background = .line
            s.effect = .none
        case .pop:
            s.highlight = .pop
            s.effect = .outline
        case .type:
            s.font = .mono
            s.fontSize = 58
            s.highlight = .reveal
        case .punch:
            s.font = .condensed
            s.fontSize = 104
            s.textCase = .upper
            s.highlight = .none
            s.effect = .outline
            s.wordsAtOnce = 1
        case .hype:
            s.font = .condensed
            s.fontSize = 84
            s.textCase = .upper
            s.highlight = .pop
            s.colorHex = "#FFE14F"
            s.effect = .outline
            s.wordsAtOnce = 3
        case .neon:
            s.font = .rounded
            s.highlight = .color
            s.colorHex = "#59E3FF"
            s.effect = .glow
        case .comic:
            s.font = .rounded
            s.fontSize = 72
            s.textHex = "#FFE14F"
            s.textCase = .upper
            s.highlight = .color
            s.colorHex = "#FFFFFF"
            s.effect = .outline
        case .story:
            s.font = .serif
            s.fontSize = 64
            s.highlight = .color
            s.colorHex = "#FFD08A"
        case .minimal:
            s.font = .rounded
            s.fontSize = 50
            s.highlight = .none
            s.background = .block
            s.effect = .none
        }
        return s
    }
}

struct CaptionStyle: Codable, Hashable {
    /// The preset this style started from; the other fields may have been edited since.
    var preset: CaptionPreset = .karaoke
    var font: CaptionFont = .heavy
    /// Point size on the 1080-wide canvas.
    var fontSize: Double = 66
    var textHex: String = "#FFFFFF"
    var highlight: CaptionHighlight = .box
    var colorHex: String = "#D4FF4F"
    var background: CaptionBackground = .none
    var effect: CaptionEffect = .shadow
    /// 0 shows the whole phrase; otherwise the phrase is shown this many words at a time.
    var wordsAtOnce: Int = 0
    var textCase: CaptionTextCase = .original
    var position: CaptionPosition = .bottom
    /// Set when the caption was dragged on the preview; overrides `position`.
    var center: CaptionCenter?

    static let sizeRange: ClosedRange<Double> = 44...120

    init(preset: CaptionPreset = .karaoke) {
        self.preset = preset
    }

    mutating func apply(_ preset: CaptionPreset) {
        let position = position
        let center = center
        self = preset.style
        self.position = position
        self.center = center
    }

    var isEdited: Bool {
        var template = preset.style
        template.position = position
        template.center = center
        return template != self
    }

    private enum CodingKeys: String, CodingKey {
        case preset, font, fontSize, textHex, highlightMode, colorHex, background, effect, wordsAtOnce, textCase, position, center
        case legacySize = "size", legacyHighlight = "highlight"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self = (try c.decodeIfPresent(CaptionPreset.self, forKey: .preset) ?? .karaoke).style
        font = try c.decodeIfPresent(CaptionFont.self, forKey: .font) ?? font
        textHex = try c.decodeIfPresent(String.self, forKey: .textHex) ?? textHex
        highlight = try c.decodeIfPresent(CaptionHighlight.self, forKey: .highlightMode) ?? highlight
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? colorHex
        background = try c.decodeIfPresent(CaptionBackground.self, forKey: .background) ?? background
        effect = try c.decodeIfPresent(CaptionEffect.self, forKey: .effect) ?? effect
        wordsAtOnce = try c.decodeIfPresent(Int.self, forKey: .wordsAtOnce) ?? wordsAtOnce
        textCase = try c.decodeIfPresent(CaptionTextCase.self, forKey: .textCase) ?? textCase
        position = try c.decodeIfPresent(CaptionPosition.self, forKey: .position) ?? position
        center = try c.decodeIfPresent(CaptionCenter.self, forKey: .center)
        if let size = try c.decodeIfPresent(Double.self, forKey: .fontSize) {
            fontSize = size
        } else if let legacy = try c.decodeIfPresent(String.self, forKey: .legacySize) {
            fontSize = ["s": 54, "m": 66, "l": 78][legacy] ?? fontSize
        }
        if try c.decodeIfPresent(Bool.self, forKey: .legacyHighlight) == false, highlight != .reveal {
            highlight = .none
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(preset, forKey: .preset)
        try c.encode(font, forKey: .font)
        try c.encode(fontSize, forKey: .fontSize)
        try c.encode(textHex, forKey: .textHex)
        try c.encode(highlight, forKey: .highlightMode)
        try c.encode(colorHex, forKey: .colorHex)
        try c.encode(background, forKey: .background)
        try c.encode(effect, forKey: .effect)
        try c.encode(wordsAtOnce, forKey: .wordsAtOnce)
        try c.encode(textCase, forKey: .textCase)
        try c.encode(position, forKey: .position)
        try c.encodeIfPresent(center, forKey: .center)
    }
}

/// Centre of the caption block as a fraction of the frame, 0...1 on both axes.
struct CaptionCenter: Codable, Hashable {
    var x: Double
    var y: Double
}

struct Word: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var text: String
    var startMs: Int
    var endMs: Int
    /// Overrides the style's text colour for this word whenever its phrase is on screen. Optional so older projects decode.
    var colorHex: String?
}

struct Phrase: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var words: [Word]

    var startMs: Int { words.first?.startMs ?? 0 }
    var endMs: Int { words.last?.endMs ?? startMs }

    func text(usesSpaces: Bool) -> String {
        words.map(\.text).joined(separator: usesSpaces ? " " : "")
    }
}

enum ProjectStatus: String, Codable {
    case ready, draft
}

/// A span of the source video in milliseconds, `start` inclusive and `end` exclusive.
struct ClipRange: Codable, Hashable {
    var start: Int
    var end: Int

    var length: Int { end - start }
    func contains(_ ms: Int) -> Bool { ms >= start && ms < end }
}

struct Project: Codable, Identifiable, Hashable {
    var schemaVersion: Int = 1
    var id: UUID = UUID()
    var title: String
    var createdAt: Date = .now
    var updatedAt: Date = .now
    var sourceFile: String
    var durationMs: Int
    var language: String?
    var phrases: [Phrase] = []
    var style: CaptionStyle = CaptionStyle()
    var waveform: [Float] = []
    var recognizedAt: Date?
    var lastExportAt: Date?
    var exportedRevision: Int?
    var revision: Int = 1
    /// Clip segments in source time, in play order, never overlapping; nil plays the whole source.
    var segmentsMs: [ClipRange]?
    /// Earlier trim model (edges, cut points, deleted pieces); read only to derive `segments` for old projects.
    var trimStartMs: Int?
    var trimEndMs: Int?
    var splitsMs: [Int]?
    var removedMs: [ClipRange]?
    /// Free text drawn over the whole clip, last on top.
    var texts: [TextLayer]?

    var segments: [ClipRange] {
        if let segmentsMs { return segmentsMs }
        let start = min(max(trimStartMs ?? 0, 0), durationMs)
        let end = min(max(trimEndMs ?? durationMs, start), durationMs)
        let cuts = Set((splitsMs ?? []).filter { $0 > start && $0 < end }).sorted()
        let edges = [start] + cuts + [end]
        return zip(edges, edges.dropFirst()).compactMap { a, b in
            guard b > a else { return nil }
            let mid = (a + b) / 2
            return (removedMs ?? []).contains { $0.contains(mid) } ? nil : ClipRange(start: a, end: b)
        }
    }

    mutating func setSegments(_ value: [ClipRange]) {
        segmentsMs = value == [ClipRange(start: 0, end: durationMs)] ? nil : value
        trimStartMs = nil
        trimEndMs = nil
        splitsMs = nil
        removedMs = nil
    }

    /// Cuts the segment under `ms` in two; both halves keep at least `minimum` ms.
    mutating func splitSegment(at ms: Int, minimum: Int) {
        var list = segments
        guard let index = list.firstIndex(where: { ms - $0.start >= minimum && $0.end - ms >= minimum }) else { return }
        let segment = list[index]
        list.replaceSubrange(index...index, with: [ClipRange(start: segment.start, end: ms), ClipRange(start: ms, end: segment.end)])
        setSegments(list)
    }

    mutating func removeSegment(at index: Int) {
        var list = segments
        guard list.count > 1, list.indices.contains(index) else { return }
        list.remove(at: index)
        setSegments(list)
    }

    /// The source spans that play and export, in order, with touching segments merged.
    var keptRanges: [ClipRange] {
        var ranges: [ClipRange] = []
        for segment in segments {
            if let last = ranges.last, last.end == segment.start {
                ranges[ranges.count - 1].end = segment.end
            } else {
                ranges.append(segment)
            }
        }
        return ranges
    }

    var clipDurationMs: Int { keptRanges.reduce(0) { $0 + $1.length } }
    var isTrimmed: Bool { keptRanges != [ClipRange(start: 0, end: durationMs)] }

    /// Source time for a position on the exported clip's timeline; past the end maps to the last kept instant.
    func sourceMs(_ outputMs: Int) -> Int {
        var remaining = max(0, outputMs)
        for range in keptRanges {
            if remaining <= range.length { return range.start + remaining }
            remaining -= range.length
        }
        return keptRanges.last?.end ?? 0
    }

    /// Position on the exported clip's timeline; a time inside a deleted gap maps to where the next piece starts.
    func outputMs(_ sourceMs: Int) -> Int {
        var elapsed = 0
        for range in keptRanges {
            if sourceMs <= range.end { return elapsed + max(0, sourceMs - range.start) }
            elapsed += range.length
        }
        return elapsed
    }

    /// Text timing is in output time, so a trim, delete or restore moves it to keep it on the same source moment.
    mutating func remapTexts(from old: Project) {
        guard texts != nil, old.keptRanges != keptRanges else { return }
        let clip = clipDurationMs
        texts = texts?.map { layer in
            var layer = layer
            layer.setTiming(
                start: layer.startMs.map { outputMs(old.sourceMs($0)) },
                end: layer.endMs.map { outputMs(old.sourceMs($0)) },
                clipMs: clip
            )
            return layer
        }
    }

    /// Captions inside the kept pieces: words cut by a piece edge are shortened, words outside every piece dropped.
    /// `shifted` moves them onto the exported clip's own timeline; otherwise they keep source time (preview).
    func trimmedPhrases(shifted: Bool = true) -> [Phrase] {
        let ranges = keptRanges
        return phrases.compactMap { phrase -> Phrase? in
            let words = phrase.words.compactMap { word -> Word? in
                let parts = ranges.compactMap { range -> ClipRange? in
                    let part = ClipRange(start: max(word.startMs, range.start), end: min(word.endMs, range.end))
                    if part.end > part.start { return part }
                    // A zero-length word still belongs to the piece it sits in.
                    return word.endMs <= word.startMs && range.contains(word.startMs) ? ClipRange(start: word.startMs, end: word.startMs) : nil
                }
                guard let first = parts.first, let last = parts.last else { return nil }
                var word = word
                word.startMs = shifted ? outputMs(first.start) : first.start
                word.endMs = shifted ? outputMs(last.end) : last.end
                return word
            }
            guard !words.isEmpty else { return nil }
            var phrase = phrase
            phrase.words = words
            return phrase
        }
    }

    func locate(_ wordID: UUID) -> (phrase: Int, word: Int)? {
        for phraseIndex in phrases.indices {
            if let wordIndex = phrases[phraseIndex].words.firstIndex(where: { $0.id == wordID }) {
                return (phraseIndex, wordIndex)
            }
        }
        return nil
    }

    mutating func deleteWord(_ wordID: UUID) {
        guard let at = locate(wordID) else { return }
        phrases[at.phrase].words.remove(at: at.word)
        if phrases[at.phrase].words.isEmpty { phrases.remove(at: at.phrase) }
    }

    mutating func setColor(_ hex: String?, for wordID: UUID) {
        guard let at = locate(wordID) else { return }
        phrases[at.phrase].words[at.word].colorHex = hex
    }

    /// The word starts a new caption; a word that already starts one is joined back to the previous caption.
    mutating func splitOrJoin(at wordID: UUID) {
        guard let at = locate(wordID) else { return }
        if at.word > 0 {
            let tail = Array(phrases[at.phrase].words[at.word...])
            phrases[at.phrase].words.removeSubrange(at.word...)
            phrases.insert(Phrase(words: tail), at: at.phrase + 1)
        } else if at.phrase > 0 {
            phrases[at.phrase - 1].words += phrases[at.phrase].words
            phrases.remove(at: at.phrase)
        }
    }

    var status: ProjectStatus {
        exportedRevision == revision ? .ready : .draft
    }

    var hasTranscript: Bool {
        recognizedAt != nil || !phrases.isEmpty
    }

    var usesSpaces: Bool { CaptionLayout.usesSpaces(language) }
}

struct ProjectSummary: Identifiable, Hashable {
    var id: UUID
    var title: String
    var createdAt: Date
    var updatedAt: Date
    var durationMs: Int
    var status: ProjectStatus
    var thumbnailURL: URL?
}

struct Transcript: Sendable {
    var language: String
    var phrases: [Phrase]
    var waveform: [Float]
}

enum ImportError: LocalizedError {
    case unreadable
    case noVideo
    case noAudio
    case tooLong
    case empty

    var errorDescription: String? {
        switch self {
        case .unreadable: "This file can’t be opened as a video."
        case .noVideo: "The file has no video track."
        case .noAudio: "The clip needs an audio track for captions."
        case .tooLong: "Clips are limited to 3 minutes."
        case .empty: "The clip has no duration."
        }
    }
}

enum TimeText {
    static func short(_ ms: Int) -> String {
        let totalSeconds = max(0, ms) / 1000
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    static func precise(_ ms: Int) -> String {
        let clamped = max(0, ms)
        let minutes = clamped / 60_000
        let seconds = (clamped % 60_000) / 1000
        let tenths = (clamped % 1000) / 100
        return String(format: "%02d:%02d.%d", minutes, seconds, tenths)
    }

    static func fine(_ ms: Int) -> String {
        let clamped = max(0, ms)
        let minutes = clamped / 60_000
        let seconds = (clamped % 60_000) / 1000
        let hundredths = (clamped % 1000) / 10
        return String(format: "%02d:%02d.%02d", minutes, seconds, hundredths)
    }

    static func srt(_ ms: Int) -> String {
        let value = max(0, ms)
        let hours = value / 3_600_000
        let minutes = (value % 3_600_000) / 60_000
        let seconds = (value % 60_000) / 1000
        let millis = value % 1000
        return String(format: "%02d:%02d:%02d,%03d", hours, minutes, seconds, millis)
    }
}
