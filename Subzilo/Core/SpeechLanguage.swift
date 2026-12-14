import Foundation
import WhisperKit

/// The language Whisper is told to expect. `auto` lets it detect the language per clip.
struct SpeechLanguage: Hashable, Identifiable, Sendable {
    let id: String

    static let auto = SpeechLanguage(id: "auto")
    static let romanUrdu = SpeechLanguage(id: "ur-Latn")

    static let all: [SpeechLanguage] = {
        let spoken = Constants.languageCodes.map(SpeechLanguage.init(id:)) + [romanUrdu]
        return [auto] + spoken.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }()

    /// Spoken Urdu and Hindi are close enough that Whisper's Hindi output, which keeps the vowels
    /// Urdu script omits, romanizes into readable Roman Urdu.
    var whisperCode: String? {
        switch self {
        case .auto: nil
        case .romanUrdu: "hi"
        default: id
        }
    }

    var title: String {
        switch self {
        case .auto: "Auto"
        case .romanUrdu: "\(Locale.current.localizedString(forLanguageCode: "ur") ?? "Urdu") (Roman)"
        default: Locale.current.localizedString(forLanguageCode: id) ?? id
        }
    }

    func output(_ text: String) -> String {
        self == .romanUrdu ? RomanUrdu.convert(text) : text
    }
}

/// Devanagari → Roman Urdu: ICU romanization, Hindi schwa deletion, then common Roman Urdu spellings.
enum RomanUrdu {
    private static let vowels: Set<String> = ["a", "ā", "i", "ī", "u", "ū", "e", "ē", "o", "ō", "ai", "au", "r̥"]
    private static let codas: Set<String> = ["ṁ", "ṃ", "m̐", "ḥ"]
    private static let spellings: [(String, String)] = [
        ("ā", "aa"), ("ī", "ee"), ("ū", "oo"), ("ē", "e"), ("ō", "o"), ("r̥", "ri"),
        ("ṁ", "n"), ("ṃ", "n"), ("m̐", "n"), ("ṅ", "n"), ("ñ", "n"), ("ṇ", "n"),
        ("ch", "chh"), ("c", "ch"), ("ṭ", "t"), ("ḍ", "d"), ("ṛ", "r"), ("ś", "sh"), ("ṣ", "sh"),
        ("ḵẖ", "kh"), ("ḵ", "kh"), ("ġ", "gh"), ("q̱", "q"), ("ẓ", "z"), ("ḥ", "h"),
    ]

    /// Words without Devanagari pass through: Whisper writes English words and numbers in Latin.
    static func convert(_ text: String) -> String {
        text.split(separator: " ", omittingEmptySubsequences: false).map { raw in
            guard raw.unicodeScalars.contains(where: { (0x0900...0x097F).contains($0.value) }) else { return String(raw) }
            return word(raw.applyingTransform(StringTransform("Devanagari-Latin"), reverse: false) ?? String(raw))
        }.joined(separator: " ")
    }

    /// Splits a word into vowels and consonants, keeping aspirates like "kh" as one consonant.
    private static func units(_ word: String) -> [String] {
        let chars = word.precomposedStringWithCanonicalMapping.map(String.init)
        var out: [String] = []
        var i = 0
        while i < chars.count {
            let c = chars[i], next = i + 1 < chars.count ? chars[i + 1] : ""
            if c == "a", next == "i" || next == "u" {
                out.append(c + next)
                i += 2
                continue
            }
            if c == "h", let last = out.last, isConsonant(last), last != "h" {
                out[out.count - 1] = last + "h"
                i += 1
                continue
            }
            out.append(c)
            i += 1
        }
        return out
    }

    private static func isConsonant(_ unit: String) -> Bool {
        !vowels.contains(unit) && !codas.contains(unit) && unit.first?.isLetter == true
    }

    private static func word(_ raw: String) -> String {
        var u = units(raw.replacingOccurrences(of: "'", with: ""))
        // An "a" after a consonant is always the inherent vowel: the independent अ only starts a word.
        var i = u.count - 1
        while i > 0 {
            if u[i] == "a", isConsonant(u[i - 1]) {
                let isLast = !u[(i + 1)...].contains { $0.first?.isLetter == true && !codas.contains($0) }
                let vowelCount = u.filter { vowels.contains($0) }.count
                let nasal = u.indices.contains(i + 1) && codas.contains(u[i + 1])
                if isLast, vowelCount > 1, !nasal {
                    u.remove(at: i)
                } else if i >= 2, vowels.contains(u[i - 2]), i + 2 < u.count, isConsonant(u[i + 1]), vowels.contains(u[i + 2]) {
                    u.remove(at: i)
                    i -= 1
                }
            }
            i -= 1
        }
        var t = u.joined()
        for (from, to) in spellings {
            t = t.replacingOccurrences(of: from, with: to)
        }
        t = t.applyingTransform(.stripDiacritics, reverse: false) ?? t
        let tail = String(t.reversed().prefix { !$0.isLetter }.reversed())
        t = String(t.dropLast(tail.count))
        // Word-final long vowels are written short: mera, ki, nahin.
        if t.count > 2, t.hasSuffix("aa") { t.removeLast() }
        if t.count > 2, t.hasSuffix("ee") { t = String(t.dropLast(2)) + "i" }
        if t.count > 3, t.hasSuffix("een") { t = String(t.dropLast(3)) + "in" }
        if t == "men" { t = "mein" }
        return t + tail
    }
}
