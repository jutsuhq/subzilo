import XCTest
import UIKit
@testable import Subzilo

final class SubziloTests: XCTestCase {
    func testSRTExampleFromSpec() {
        let phrase = Phrase(words: [
            Word(text: "¡Hola,", startMs: 120, endMs: 800),
            Word(text: "mundo!", startMs: 800, endMs: 1540)
        ])
        let srt = SRTBuilder.make(phrases: [phrase], usesSpaces: true)
        XCTAssertEqual(srt, "1\n00:00:00,120 --> 00:00:01,540\n¡Hola, mundo!\n")
    }

    func testSRTAcrossMinute() {
        let phrase = Phrase(words: [
            Word(text: "One", startMs: 61_500, endMs: 62_000)
        ])
        let srt = SRTBuilder.make(phrases: [phrase], usesSpaces: true)
        XCTAssertTrue(srt.contains("00:01:01,500 --> 00:01:02,000"))
        XCTAssertTrue(srt.contains("One"))
    }

    func testLayoutStaysInsideSafeArea() {
        let words = (0..<14).map { index in
            Word(text: "word\(index)", startMs: index * 200, endMs: index * 200 + 180)
        }
        let layout = CaptionLayout(
            phrases: [Phrase(words: words)],
            style: CaptionStyle(),
            canvas: CGSize(width: 1080, height: 1920),
            language: "en"
        )
        XCTAssertFalse(layout.phrases.isEmpty)
        for phrase in layout.phrases {
            XCTAssertLessThanOrEqual(phrase.rect.maxX, 1080 * 0.92 + 1)
            XCTAssertGreaterThanOrEqual(phrase.rect.minX, 1080 * 0.08 - 1)
            XCTAssertLessThanOrEqual(phrase.rect.maxY, 1920 * 0.88 + 1)
            XCTAssertGreaterThanOrEqual(phrase.rect.minY, 1920 * 0.12 - 1)
        }
    }

    func testLastLineNeverHoldsSingleWord() {
        for count in 3...14 {
            let words = (0..<count).map { index in
                Word(text: "word\(index)", startMs: index * 200, endMs: index * 200 + 180)
            }
            let layout = CaptionLayout(phrases: [Phrase(words: words)], style: CaptionStyle(), language: "en")
            let lines = layout.phrases[0].lines
            if lines.count > 1 {
                XCTAssertGreaterThan(lines[lines.count - 1].parts.count, 1, "\(count) words")
            }
        }
    }

    func testActiveWordBoundaries() {
        let first = Word(text: "first", startMs: 0, endMs: 100)
        let second = Word(text: "second", startMs: 100, endMs: 200)
        let layout = CaptionLayout(
            phrases: [Phrase(words: [first, second])],
            style: CaptionStyle(),
            language: "en"
        )
        XCTAssertEqual(layout.state(at: 0)?.activeWord, first.id)
        XCTAssertEqual(layout.state(at: 99)?.activeWord, first.id)
        XCTAssertEqual(layout.state(at: 100)?.activeWord, second.id)
        XCTAssertNil(layout.state(at: 200))
    }

    func testWordsAtOnceSplitsPhraseWithoutGaps() {
        let words = (0..<5).map { Word(text: "w\($0)", startMs: $0 * 400, endMs: $0 * 400 + 300) }
        var style = CaptionStyle()
        style.wordsAtOnce = 2
        let layout = CaptionLayout(phrases: [Phrase(words: words)], style: style, language: "en")

        XCTAssertEqual(layout.phrases.map(\.startMs), [0, 800, 1600])
        XCTAssertEqual(layout.phrases.map(\.endMs), [800, 1600, 1900])
        XCTAssertEqual(layout.state(at: 750)?.phrase.lines.flatMap(\.parts).map(\.text), ["w0", "w1"])
        XCTAssertEqual(layout.state(at: 1700)?.phrase.lines.flatMap(\.parts).map(\.text), ["w4"])
    }

    func testLegacyStyleDecodes() throws {
        let json = ##"{"preset":"boldBox","size":"l","colorHex":"#59E3FF","highlight":false,"textCase":"upper","position":"top"}"##
        let style = try JSONDecoder().decode(CaptionStyle.self, from: Data(json.utf8))

        XCTAssertEqual(style.preset, .boldBox)
        XCTAssertEqual(style.fontSize, 78)
        XCTAssertEqual(style.background, .line)
        XCTAssertEqual(style.highlight, .none)
        XCTAssertEqual(style.colorHex, "#59E3FF")
        XCTAssertEqual(style.position, .top)
    }

    func testPresetKeepsPositionAndTracksEdits() throws {
        var style = CaptionStyle()
        style.position = .top
        style.apply(.neon)
        XCTAssertEqual(style.position, .top)
        XCTAssertFalse(style.isEdited)

        style.fontSize = 90
        XCTAssertTrue(style.isEdited)
        let roundTrip = try JSONDecoder().decode(CaptionStyle.self, from: JSONEncoder().encode(style))
        XCTAssertEqual(roundTrip, style)
    }

    func testStatusFollowsExportedRevision() {
        var project = Project(title: "Test", sourceFile: "source.mov", durationMs: 1000)
        project.revision = 3
        XCTAssertEqual(project.status, .draft)
        project.exportedRevision = 3
        XCTAssertEqual(project.status, .ready)
        project.revision = 4
        XCTAssertEqual(project.status, .draft)
    }

    func testSplitMakesTwoSegmentsWithOwnEdges() {
        var project = Project(title: "Test", sourceFile: "source.mov", durationMs: 10_000)
        project.splitSegment(at: 4000, minimum: 300)
        XCTAssertEqual(project.segments, [ClipRange(start: 0, end: 4000), ClipRange(start: 4000, end: 10_000)])
        XCTAssertEqual(project.keptRanges, [ClipRange(start: 0, end: 10_000)])

        var segments = project.segments
        segments[0].end = 3000
        segments[1].start = 5000
        project.setSegments(segments)
        XCTAssertEqual(project.keptRanges, [ClipRange(start: 0, end: 3000), ClipRange(start: 5000, end: 10_000)])
        XCTAssertEqual(project.clipDurationMs, 8000)
        XCTAssertEqual(project.outputMs(5000), 3000)

        project.removeSegment(at: 0)
        XCTAssertEqual(project.segments, [ClipRange(start: 5000, end: 10_000)])
        project.removeSegment(at: 0)
        XCTAssertEqual(project.segments.count, 1)
    }

    func testLegacyTrimBecomesSegments() {
        var project = Project(title: "Test", sourceFile: "source.mov", durationMs: 10_000)
        project.trimStartMs = 1000
        project.splitsMs = [4000, 7000]
        project.removedMs = [ClipRange(start: 4000, end: 7000)]
        XCTAssertEqual(project.segments, [ClipRange(start: 1000, end: 4000), ClipRange(start: 7000, end: 10_000)])
    }

    func testDroppedFontsDecodeToClosestKept() throws {
        let decoded = try JSONDecoder().decode([CaptionFont].self, from: Data(#"["avenir","futura","didot","typewriter","marker","bebas"]"#.utf8))
        XCTAssertEqual(decoded, [.montserrat, .bebas, .elegant, .heavy, .marker, .bebas])
    }

    func testBundledFontsLoad() {
        for font: CaptionFont in [.tiktok, .montserrat, .poppins, .bebas, .anton, .archivo, .bangers, .luckiest, .marker, .pacifico, .elegant] {
            XCTAssertNotEqual(font.uiFont(40).fontName, UIFont.systemFont(ofSize: 40, weight: .heavy).fontName, "\(font) fell back to the system font")
        }
    }

    func testRotatedTextTakesTapsAlongItsTurn() throws {
        let canvas = CGSize(width: 1080, height: 1920)
        var layer = TextLayer()
        layer.text = "A long title line"
        layer.center = CaptionCenter(x: 0.5, y: 0.5)
        let rect = TextLayerLayout(layer, canvas: canvas).rect
        let endOfLine = CGPoint(x: rect.maxX - 10, y: rect.midY)
        XCTAssertTrue(layer.contains(endOfLine, canvas: canvas, slop: 0))
        layer.rotation = .pi / 2
        XCTAssertFalse(layer.contains(endOfLine, canvas: canvas, slop: 0))
        XCTAssertTrue(layer.contains(CGPoint(x: rect.midX, y: rect.midY + rect.width / 2 - 10), canvas: canvas, slop: 0))
        let old = try JSONDecoder().decode(TextLayer.self, from: JSONEncoder().encode(TextLayer()))
        XCTAssertNil(old.rotation)
    }

    func testRomanUrduFromDevanagari() {
        XCTAssertEqual(
            RomanUrdu.convert("आज हम आपको दिखाएंगे कि यह चीज़ कैसे बनती है।"),
            "aaj ham aapko dikhaaenge ki yah cheez kaise banti hai."
        )
        XCTAssertEqual(RomanUrdu.convert("मेरा नाम अली है"), "mera naam ali hai")
        XCTAssertEqual(RomanUrdu.convert("ख़ुश ख़याल"), "khush khayaal")
    }

    func testRomanUrduKeepsLatinWords() {
        XCTAssertEqual(RomanUrdu.convert("इस video को share करें 2024"), "is video ko share karen 2024")
    }

    func testRomanUrduSitsNextToUrdu() {
        let ids = SpeechLanguage.all.map(\.id)
        XCTAssertEqual(ids.first, "auto")
        XCTAssertEqual(ids.filter { $0 == "ur-Latn" }.count, 1)
        let urdu = ids.firstIndex(of: "ur")!
        XCTAssertEqual(ids[urdu + 1], "ur-Latn")
    }

    @MainActor
    func testLiteHasNoRomanUrdu() {
        let store = ModelStore()
        let saved = (store.variantID, store.speechLanguage)
        defer { store.select(saved.0); store.speechLanguage = saved.1 }
        store.select("turbo")
        XCTAssertTrue(store.speechLanguages.contains(.romanUrdu))
        store.speechLanguage = .romanUrdu
        store.select("lite")
        XCTAssertFalse(store.speechLanguages.contains(.romanUrdu))
        XCTAssertEqual(store.speechLanguage, .auto)
    }
}
