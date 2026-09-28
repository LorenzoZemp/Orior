import CoreGraphics
import Testing
@testable import Orior

/// Point's reading pipeline: which words get highlights, and where they land.
struct ContentWordFilterTests {
    @Test func keepsContentWordsAndSkipsGrammar() {
        let line = "It is said that the soldiers of Rome were given a salary, and it keeps a faint memory."
        let kept = ContentWordFilter().contentWords(in: line).map { String(line[$0]) }

        #expect(Set(["said", "soldiers", "Rome", "given", "salary", "keeps", "faint", "memory"]).isSubset(of: Set(kept)))
        #expect(Set(kept).isDisjoint(with: ["It", "is", "that", "the", "of", "were", "a", "and", "it"]))
    }
}

struct PreviewMappingTests {
    /// A portrait 1080×1920 frame filling a 402×874 screen: the frame is scaled
    /// to the screen's height and cropped at the sides.
    @Test func aspectFillScalesToHeightAndCropsTheSides() {
        let image = CGSize(width: 1080, height: 1920)
        let screen = CGSize(width: 402, height: 874)
        let scale = 874.0 / 1920.0
        let cropped = (1080 * scale - 402) / 2

        let centre = PreviewMapping.viewRect(for: CGRect(x: 0.5, y: 0.5, width: 0, height: 0), imageSize: image, in: screen)
        #expect(abs(centre.midX - 201) < 0.01 && abs(centre.midY - 437) < 0.01)

        let word = PreviewMapping.viewRect(for: CGRect(x: 0.1, y: 0.2, width: 0.2, height: 0.05), imageSize: image, in: screen)
        #expect(abs(word.minX - (0.1 * 1080 * scale - cropped)) < 0.01)
        #expect(abs(word.minY - 0.2 * 874) < 0.01)
        #expect(abs(word.width - 0.2 * 1080 * scale) < 0.01)
    }
}

/// Vision reads the printed still page the Simulator uses in place of the camera.
@MainActor
struct TextRecognizerTests {
    @Test func readsTheContentWordsOfAPrintedPage() async throws {
        let page = try #require(StillFrame.page())
        let words = await TextRecognizer().recognize(page)
        let texts = Set(words.map(\.text))

        #expect(texts.isSuperset(of: ["salary", "soldiers", "memory"]))
        #expect(!texts.contains("the"))
        // "salary" sits on the page, in the upper half of the frame.
        let salary = try #require(words.first { $0.text == "salary" })
        #expect(CGRect(x: 0, y: 0, width: 1, height: 0.6).contains(salary.box))
        #expect(salary.box.width > 0.05 && salary.box.height > 0.01)
    }
}

/// Only words Orior can say something about get a highlight.
struct WordVocabularyTests {
    @Test func knowsRealWordsAndIgnoresMisreads() {
        let vocabulary = WordVocabulary(store: Fixture.store)
        #expect(vocabulary.knows("salary"))
        #expect(vocabulary.knows("Salaries"))
        #expect(!vocabulary.knows("tresure"))
    }
}

/// The preview layer wants points in the sensor's unrotated landscape space.
struct PreviewMapperTests {
    @Test func portraitPointsTurnIntoSensorSpace() {
        // Portrait top-left is the sensor's bottom-left; top-right its top-left.
        #expect(PreviewMapper.sensorPoint(for: CGPoint(x: 0, y: 0)) == CGPoint(x: 0, y: 1))
        #expect(PreviewMapper.sensorPoint(for: CGPoint(x: 1, y: 0)) == CGPoint(x: 0, y: 0))
        #expect(PreviewMapper.sensorPoint(for: CGPoint(x: 1, y: 1)) == CGPoint(x: 1, y: 0))
    }
}

/// A tilted word keeps a snug, tilted outline instead of a big upright box.
struct ScreenWordTests {
    @Test func tiltedCornersGiveTheWordsOwnSizeAndAngle() {
        // A 100×20 word turned 30° clockwise about (200, 300).
        let angle = Double.pi / 6
        func corner(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: 200 + x * cos(angle) - y * sin(angle), y: 300 + x * sin(angle) + y * cos(angle))
        }
        let word = ScreenWord(topLeft: corner(-50, -10), topRight: corner(50, -10),
                              bottomRight: corner(50, 10), bottomLeft: corner(-50, 10))

        #expect(abs(word.center.x - 200) < 1e-6 && abs(word.center.y - 300) < 1e-6)
        #expect(abs(word.size.width - 100) < 1e-6 && abs(word.size.height - 20) < 1e-6)
        #expect(abs(word.angle - angle) < 1e-9)
    }
}
