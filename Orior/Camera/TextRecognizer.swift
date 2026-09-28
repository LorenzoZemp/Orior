import CoreGraphics
import CoreVideo
import Vision

/// The four corners of a word as printed, so a tilted word keeps a tilted,
/// snug outline. Normalised (0…1) with a top-left origin, like SwiftUI;
/// "top" is the top of the letters, whatever the word's angle.
nonisolated struct WordQuad: Hashable, Sendable {
    var topLeft: CGPoint
    var topRight: CGPoint
    var bottomRight: CGPoint
    var bottomLeft: CGPoint

    /// An upright rectangle.
    init(_ rect: CGRect) {
        topLeft = CGPoint(x: rect.minX, y: rect.minY)
        topRight = CGPoint(x: rect.maxX, y: rect.minY)
        bottomRight = CGPoint(x: rect.maxX, y: rect.maxY)
        bottomLeft = CGPoint(x: rect.minX, y: rect.maxY)
    }

    init(topLeft: CGPoint, topRight: CGPoint, bottomRight: CGPoint, bottomLeft: CGPoint) {
        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomRight = bottomRight
        self.bottomLeft = bottomLeft
    }

    var corners: [CGPoint] { [topLeft, topRight, bottomRight, bottomLeft] }

    /// The upright rectangle around it, for matching and overlap.
    var bounds: CGRect {
        let xs = corners.map(\.x), ys = corners.map(\.y)
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }

    func map(_ transform: (CGPoint) -> CGPoint) -> WordQuad {
        WordQuad(topLeft: transform(topLeft), topRight: transform(topRight),
                 bottomRight: transform(bottomRight), bottomLeft: transform(bottomLeft))
    }

    func offsetBy(dx: CGFloat, dy: CGFloat) -> WordQuad {
        map { CGPoint(x: $0.x + dx, y: $0.y + dy) }
    }

    /// Corner by corner, `t` of the way to `other`.
    func blended(towards other: WordQuad, by t: CGFloat) -> WordQuad {
        func mix(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
        return WordQuad(topLeft: mix(topLeft, other.topLeft), topRight: mix(topRight, other.topRight),
                        bottomRight: mix(bottomRight, other.bottomRight), bottomLeft: mix(bottomLeft, other.bottomLeft))
    }
}

/// A content word Vision read, and where it sits in the frame.
nonisolated struct RecognizedWord: Hashable, Sendable {
    let text: String
    let quad: WordQuad

    var box: CGRect { quad.bounds }

    init(text: String, quad: WordQuad) {
        self.text = text
        self.quad = quad
    }

    /// An upright word (tests, the still page).
    init(text: String, box: CGRect) {
        self.init(text: text, quad: WordQuad(box))
    }
}

/// Reads printed text with Vision and returns each content word's corners.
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
        // The default ignores text shorter than 1/32 of the frame, which drops
        // ordinary print held at reading distance.
        request.minimumTextHeightFraction = 1.0 / 80
        return request
    }

    private func words(in observations: [RecognizedTextObservation]) -> [RecognizedWord] {
        // One filter (and so one NLTagger) per frame, used on this thread only.
        let filter = ContentWordFilter()
        return observations.flatMap { observation -> [RecognizedWord] in
            guard let line = observation.topCandidates(1).first else { return [] }
            return filter.contentWords(in: line.string).compactMap { range -> RecognizedWord? in
                guard let word = line.boundingBox(for: range) else { return nil }
                // Vision's origin is bottom-left; flip each corner to top-left.
                func flipped(_ point: NormalizedPoint) -> CGPoint { CGPoint(x: point.x, y: 1 - point.y) }
                let quad = WordQuad(topLeft: flipped(word.topLeft), topRight: flipped(word.topRight),
                                    bottomRight: flipped(word.bottomRight), bottomLeft: flipped(word.bottomLeft))
                return RecognizedWord(text: String(line.string[range]), quad: quad)
            }
        }
    }
}
