import Foundation

enum SRTBuilder {
    static func make(phrases: [Phrase], usesSpaces: Bool) -> String {
        var blocks: [String] = []
        var index = 1
        for phrase in phrases where !phrase.words.isEmpty {
            let text = phrase.text(usesSpaces: usesSpaces)
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            blocks.append("\(index)\n\(TimeText.srt(phrase.startMs)) --> \(TimeText.srt(phrase.endMs))\n\(text)")
            index += 1
        }
        return blocks.joined(separator: "\n\n") + (blocks.isEmpty ? "" : "\n")
    }

    static func make(project: Project) -> String {
        make(phrases: project.phrases, usesSpaces: project.usesSpaces)
    }
}
