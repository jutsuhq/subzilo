import Foundation

struct DemoTranscript: Decodable {
    let language: String
    let phrases: [DemoPhrase]
}

struct DemoPhrase: Decodable {
    let words: [DemoWord]
}

struct DemoWord: Decodable {
    let text: String
    let startMs: Int
    let endMs: Int
}

enum DemoData {
    static var videoURL: URL? {
        Bundle.main.url(forResource: "demo", withExtension: "mp4")
    }

    static func transcript() -> (language: String, phrases: [Phrase])? {
        guard let url = Bundle.main.url(forResource: "demo", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let demo = try? JSONDecoder().decode(DemoTranscript.self, from: data) else {
            return nil
        }
        let phrases = demo.phrases.map { phrase in
            Phrase(words: phrase.words.map { Word(text: $0.text, startMs: $0.startMs, endMs: $0.endMs) })
        }
        return (demo.language, phrases)
    }
}
