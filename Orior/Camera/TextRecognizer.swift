import CoreGraphics
import CoreVideo
import Vision

/// A content word Vision read, and where it sits in the frame: a normalised
/// rect (0…1) with a top-left origin, like SwiftUI.
nonisolated struct RecognizedWord: Hashable, Sendable {
    let text: String
    let box: CGRect
}

/// One recognised frame: its words and the frame's pixel size (needed to map
/// boxes onto the aspect-filled preview).
nonisolated struct RecognizedFrame: Sendable {
    let words: [RecognizedWord]
    let imageSize: CGSize
}

/// Reads printed text with Vision and returns each content word's box.
///
/// `.accurate` recognition gives word-level boxes (`.fast` only gives
/// characters). Each word's box comes from `boundingBox(for:)` on its range
/// within the recognised line.
nonisolated struct TextRecognizer: Sendable {
    /// `sending`: the buffer is handed over to Vision for this one read.
    func recognize(_ pixels: sending CVPixelBuffer) async -> [RecognizedWord] {
        let observations = try? await request.perform(on: pixels, orientation: .up)
        return words(in: observations ?? [])
    }

    func recognize(_ image: CGImage) async -> [RecognizedWord] {
        let observations = try? await request.perform(on: image, orientation: .up)
        return words(in: observations ?? [])
    }

    private var request: RecognizeTextRequest {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = [Locale.Language(identifier: "en-US")]
        return request
    }

    private func words(in observations: [RecognizedTextObservation]) -> [RecognizedWord] {
        // One filter (and so one NLTagger) per frame, used on this thread only.
        let filter = ContentWordFilter()
        return observations.flatMap { observation -> [RecognizedWord] in
            guard let line = observation.topCandidates(1).first else { return [] }
            return filter.contentWords(in: line.string).compactMap { range -> RecognizedWord? in
                guard let word = line.boundingBox(for: range) else { return nil }
                // Vision's origin is bottom-left; flip to top-left.
                let box = word.boundingBox.verticallyFlipped().cgRect
                return RecognizedWord(text: String(line.string[range]), box: box)
            }
        }
    }
}
