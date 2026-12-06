import Foundation
import CoreGraphics
import UIKit

struct CaptionLayout {
    struct Part: Identifiable {
        let id = UUID()
        let wordID: UUID
        let text: String
        let rect: CGRect
    }

    struct Line {
        let rect: CGRect
        let parts: [Part]
        let baseline: CGFloat
    }

    struct PhraseBox {
        let phraseID: UUID
        let lines: [Line]
        let rect: CGRect
        let startMs: Int
        let endMs: Int
    }

    let canvas: CGSize
    let style: CaptionStyle
    let font: UIFont
    let fontSize: CGFloat
    /// Horizontal padding of a highlight pill; kept under half a space so neighbouring pills never touch.
    let pillPadding: CGFloat
    let safeRect: CGRect
    let phrases: [PhraseBox]
    let wordIntervals: [UUID: ClosedRange<Int>]
    let wordColors: [UUID: UIColor]

    /// The 9:16 canvas layouts and font sizes are designed on; other render sizes scale from it.
    static let canvas = CGSize(width: 1080, height: 1920)

    init(phrases: [Phrase], style: CaptionStyle, canvas: CGSize = CaptionLayout.canvas, language: String? = nil) {
        self.canvas = canvas
        self.style = style
        let scale = canvas.width / 1080
        fontSize = CGFloat(style.fontSize) * scale
        font = style.font.uiFont(fontSize)
        safeRect = CGRect(
            x: canvas.width * 0.08,
            y: canvas.height * 0.12,
            width: canvas.width * 0.84,
            height: canvas.height * 0.68
        )

        let usesSpaces = Self.usesSpaces(language)
        // A popped word grows past its slot, so its neighbours need a wider gap.
        let spaceWidth = usesSpaces
            ? (" " as NSString).size(withAttributes: [.font: font]).width * (style.highlight == .pop ? 1.6 : 1)
            : 0
        pillPadding = usesSpaces ? spaceWidth * 0.4 : fontSize * 0.04
        let lineHeight = ceil(font.lineHeight * 1.08)
        let maxWidth = safeRect.width

        var boxes: [PhraseBox] = []
        var intervals: [UUID: ClosedRange<Int>] = [:]
        var wordColors: [UUID: UIColor] = [:]

        for group in Self.groups(phrases, wordsAtOnce: style.wordsAtOnce) {
            let phrase = group.phrase
            struct Pending {
                var wordID: UUID
                var text: String
                var width: CGFloat
                var startMs: Int
                var endMs: Int
            }
            var lines: [[Pending]] = [[]]
            var lineWidths: [CGFloat] = [0]

            for word in phrase.words {
                let display = Self.applyCase(word.text, style.textCase)
                intervals[word.id] = word.startMs...max(word.startMs, word.endMs)
                if let hex = word.colorHex { wordColors[word.id] = UIColor(hexString: hex) }
                let pieces = Self.pieces(display, font: font, maxWidth: maxWidth)
                for piece in pieces {
                    let width = (piece as NSString).size(withAttributes: [.font: font]).width
                    let separator = lines[lines.count - 1].isEmpty ? 0 : spaceWidth
                    if !lines[lines.count - 1].isEmpty && lineWidths[lineWidths.count - 1] + separator + width > maxWidth {
                        lines.append([])
                        lineWidths.append(0)
                    }
                    let pending = Pending(
                        wordID: word.id,
                        text: piece,
                        width: width,
                        startMs: word.startMs,
                        endMs: word.endMs
                    )
                    if !lines[lines.count - 1].isEmpty {
                        lineWidths[lineWidths.count - 1] += spaceWidth
                    }
                    lines[lines.count - 1].append(pending)
                    lineWidths[lineWidths.count - 1] += width
                }
            }

            // Avoid a one-word last line: pull the previous line's last word down when it still fits.
            let last = lines.count - 1
            if last > 0, lines[last].count == 1, lines[last - 1].count >= 2,
               let moved = lines[last - 1].last,
               lineWidths[last] + spaceWidth + moved.width <= maxWidth {
                lines[last - 1].removeLast()
                lineWidths[last - 1] -= moved.width + spaceWidth
                lines[last].insert(moved, at: 0)
                lineWidths[last] += moved.width + spaceWidth
            }

            let blockHeight = CGFloat(lines.count) * lineHeight
            var blockTop: CGFloat
            var centerX = safeRect.midX
            if let center = style.center {
                let margin = canvas.height * 0.04
                blockTop = min(max(canvas.height * center.y - blockHeight / 2, margin), canvas.height - margin - blockHeight)
                centerX = canvas.width * center.x
            } else {
                switch style.position {
                case .top: blockTop = safeRect.minY + 6
                case .center: blockTop = safeRect.midY - blockHeight / 2
                case .bottom: blockTop = safeRect.maxY - blockHeight - 6
                }
            }

            var builtLines: [Line] = []
            for (lineIndex, pendingLine) in lines.enumerated() where !pendingLine.isEmpty {
                let width = lineWidths[lineIndex]
                let edge = canvas.width * 0.04
                let lineX = min(max(centerX - width / 2, edge), canvas.width - edge - width)
                var x = lineX
                let y = blockTop + CGFloat(lineIndex) * lineHeight
                var parts: [Part] = []
                for (partIndex, pending) in pendingLine.enumerated() {
                    if partIndex > 0 { x += spaceWidth }
                    parts.append(Part(wordID: pending.wordID, text: pending.text, rect: CGRect(x: x, y: y, width: pending.width, height: lineHeight)))
                    x += pending.width
                }
                builtLines.append(
                    Line(
                        rect: CGRect(x: lineX, y: y, width: width, height: lineHeight),
                        parts: parts,
                        baseline: y + (lineHeight - font.lineHeight) / 2 + font.ascender
                    )
                )
            }

            let rect = builtLines.map(\.rect).reduce(CGRect.null) { $0.union($1) }
            boxes.append(PhraseBox(phraseID: phrase.id, lines: builtLines, rect: rect, startMs: group.startMs, endMs: max(group.startMs, group.endMs)))
        }

        self.phrases = boxes
        self.wordIntervals = intervals
        self.wordColors = wordColors
    }

    func state(at ms: Int) -> (phrase: PhraseBox, activeWord: UUID?)? {
        for phrase in phrases where ms >= phrase.startMs && ms < phrase.endMs {
            let active = phrase.lines
                .flatMap(\.parts)
                .first { part in
                    guard let range = wordIntervals[part.wordID] else { return false }
                    return ms >= range.lowerBound && ms < range.upperBound
                }?
                .wordID
            return (phrase, active)
        }
        return nil
    }

    /// Splits phrases into groups of `wordsAtOnce` words (0 keeps whole phrases). A group stays on screen
    /// until the next group of the same phrase starts, so the caption never blinks between words.
    private static func groups(_ phrases: [Phrase], wordsAtOnce: Int) -> [(phrase: Phrase, startMs: Int, endMs: Int)] {
        phrases.filter { !$0.words.isEmpty }.flatMap { phrase -> [(phrase: Phrase, startMs: Int, endMs: Int)] in
            guard wordsAtOnce > 0, phrase.words.count > wordsAtOnce else {
                return [(phrase, phrase.startMs, phrase.endMs)]
            }
            let chunks = stride(from: 0, to: phrase.words.count, by: wordsAtOnce).map {
                Phrase(words: Array(phrase.words[$0..<min($0 + wordsAtOnce, phrase.words.count)]))
            }
            return chunks.enumerated().map { index, chunk in
                let end = index + 1 < chunks.count ? chunks[index + 1].startMs : phrase.endMs
                return (chunk, chunk.startMs, end)
            }
        }
    }

    private static func applyCase(_ text: String, _ textCase: CaptionTextCase) -> String {
        switch textCase {
        case .original: text
        case .upper: text.uppercased()
        case .lower: text.lowercased()
        }
    }

    /// Chinese, Japanese and Korean captions join words without spaces.
    static func usesSpaces(_ language: String?) -> Bool {
        guard let language else { return true }
        let code = language.lowercased()
        return !(code.hasPrefix("zh") || code.hasPrefix("ja") || code.hasPrefix("ko") || code.hasPrefix("yue"))
    }

    static func pieces(_ text: String, font: UIFont, maxWidth: CGFloat) -> [String] {
        let full = (text as NSString).size(withAttributes: [.font: font]).width
        guard full > maxWidth, text.count > 1 else { return [text] }
        var pieces: [String] = []
        var current = ""
        for character in text {
            let candidate = current + String(character)
            if !current.isEmpty, (candidate as NSString).size(withAttributes: [.font: font]).width > maxWidth {
                pieces.append(current)
                current = String(character)
            } else {
                current = candidate
            }
        }
        if !current.isEmpty { pieces.append(current) }
        return pieces
    }
}
