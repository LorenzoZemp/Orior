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
