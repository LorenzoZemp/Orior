import CoreGraphics
import Foundation

/// A word on the page that Orior has locked on to. Its `id` stays the same
/// while the word stays in view, so its highlight glides instead of flashing.
nonisolated struct TrackedWord: Identifiable, Hashable, Sendable {
    let id: Int
    let text: String
    let fold: String
    /// Its corners in the current frame (tilted with the page).
    var quad: WordQuad
    /// The upright rectangle around it.
    var box: CGRect { quad.bounds }
    var lastSeen: TimeInterval
    var sightings: Int

    /// Seen at least twice: a real word rather than a one-off misread.
    var isConfirmed: Bool { sightings >= 2 }
}

/// Keeps words locked on between readings, and decides when to lift one.
///
/// - Vision readings are matched to the words already tracked (same spelling,
///   nearby), so each keeps its identity; a word missed by one reading survives
///   briefly instead of flashing off.
/// - Between readings, `shift(by:)` moves every box with the camera (from
///   image registration), so highlights stay on their words.
/// - Lift: exactly one confirmed word in view, held steady (its box overlapping
///   where it started by 60%+) for half a second. A lifted word is then
///   suppressed until it has been gone for 0.4 s, so dismissing the sheet
///   doesn't lift it again straight away.
///
/// A pure value type, so the rules are unit-tested with synthetic timelines.
nonisolated struct WordTracker: Sendable {
    /// How long a word survives without being read again.
    static let forgetAfter: TimeInterval = 0.9
    /// A word read this recently counts as in view for lifting.
    static let freshness: TimeInterval = 0.7
    static let holdTime: TimeInterval = 0.5
    static let steadyOverlap: CGFloat = 0.6
    static let releaseAfter: TimeInterval = 0.4

    private(set) var words: [TrackedWord] = []
    private var nextID = 1
    private var steady: (id: Int, box: CGRect, since: TimeInterval)?
    /// Suppressed spellings and when each was last in view.
    private var suppressed: [String: TimeInterval] = [:]

    var confirmed: [TrackedWord] { words.filter(\.isConfirmed) }

    /// Merges one Vision reading into the tracked words.
    mutating func ingest(_ recognized: [RecognizedWord], at now: TimeInterval) {
        var existing = words
        var unmatched = Set(existing.indices)
        var fresh: [TrackedWord] = []
        for word in recognized {
            let fold = word.text.etymologyFold
            let match = unmatched
                .filter { existing[$0].fold == fold && Self.isNear(existing[$0].box, word.box) }
                .min { Self.distance(existing[$0].box, word.box) < Self.distance(existing[$1].box, word.box) }
            if let index = match {
                unmatched.remove(index)
                // Mostly trust the new reading (it corrects any tracking drift),
                // keeping a little of the old box to calm jitter.
                existing[index].quad = existing[index].quad.blended(towards: word.quad, by: 0.8)
                existing[index].lastSeen = now
                existing[index].sightings += 1
            } else {
                fresh.append(TrackedWord(id: nextID, text: word.text, fold: fold, quad: word.quad,
                                         lastSeen: now, sightings: 1))
                nextID += 1
            }
        }
        words = (existing + fresh).filter { now - $0.lastSeen <= Self.forgetAfter && Self.isInFrame($0.box) }
        refreshSuppression(at: now)
    }

    /// Moves every word with the camera (normalised offset of the page).
    mutating func shift(by offset: CGVector, at now: TimeInterval) {
        for index in words.indices {
            words[index].quad = words[index].quad.offsetBy(dx: offset.dx, dy: offset.dy)
        }
        words.removeAll { !Self.isInFrame($0.box) }
        refreshSuppression(at: now)
    }

    /// The word to lift now, if one has been held steady on its own long
    /// enough. Returning it suppresses it.
    mutating func liftCandidate(at now: TimeInterval) -> TrackedWord? {
        let inView = confirmed.filter { now - $0.lastSeen <= Self.freshness }
        guard inView.count == 1, let word = inView.first else {
            steady = nil
            return nil
        }
        if let steady, steady.id == word.id, Self.overlap(steady.box, word.box) >= Self.steadyOverlap {
            guard now - steady.since >= Self.holdTime, suppressed[word.fold] == nil else { return nil }
            suppressed[word.fold] = now
            self.steady = nil
            return word
        }
        steady = (word.id, word.box, now)
        return nil
    }

    /// Stops a word lifting (again) until it has left the frame.
    mutating func suppress(_ fold: String, at now: TimeInterval) {
        suppressed[fold] = now
    }

    /// Forgets the words (the page may have changed), keeping suppression.
    mutating func reset() {
        words = []
        steady = nil
    }

    // MARK: - Geometry

    private mutating func refreshSuppression(at now: TimeInterval) {
        let present = Set(words.map(\.fold))
        for fold in suppressed.keys where present.contains(fold) {
            suppressed[fold] = now
        }
        suppressed = suppressed.filter { now - $0.value <= Self.releaseAfter }
    }

    private static func isInFrame(_ box: CGRect) -> Bool {
        box.intersects(CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    private static func distance(_ a: CGRect, _ b: CGRect) -> CGFloat {
        hypot(a.midX - b.midX, a.midY - b.midY)
    }

    /// Close enough to be the same word: within about two line heights.
    private static func isNear(_ a: CGRect, _ b: CGRect) -> Bool {
        distance(a, b) < max(a.height, b.height) * 2
    }

    /// Intersection over union.
    static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let common = a.intersection(b)
        guard !common.isNull else { return 0 }
        let shared = common.width * common.height
        let union = a.width * a.height + b.width * b.height - shared
        return union > 0 ? shared / union : 0
    }
}
