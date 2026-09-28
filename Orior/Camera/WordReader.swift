import CoreGraphics
import Foundation
import Synchronization

/// What Point draws: the locked-on words, the frame size to map them with,
/// and a word to lift, if the tracker picked one.
nonisolated struct ReaderSnapshot: Sendable {
    let words: [TrackedWord]
    let imageSize: CGSize
    let lift: TrackedWord?
}

/// The thread-safe home of the `WordTracker`. Camera frames (or the debug
/// still page) feed it readings and camera motion from background queues;
/// Point listens for snapshots.
nonisolated final class WordReader: Sendable {
    private struct State {
        var tracker = WordTracker()
        var imageSize = CGSize.zero
        var active = false
        var autoLift = true
        /// A lift waiting for Point; repeated in every snapshot until reading
        /// pauses, so it can't be dropped.
        var pendingLift: TrackedWord?
        /// Total camera motion so far, to correct readings for movement that
        /// happened while Vision was busy.
        var travelled = CGVector.zero
        var continuation: AsyncStream<ReaderSnapshot>.Continuation?
    }

    private let state = Mutex(State())
    private let vocabulary: WordVocabulary

    init(vocabulary: WordVocabulary = WordVocabulary()) {
        self.vocabulary = vocabulary
    }

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// A fresh stream for each listener. (Point's listening task is cancelled
    /// whenever another screen covers it, which ends that stream for good.)
    func updates() -> AsyncStream<ReaderSnapshot> {
        let (stream, continuation) = AsyncStream.makeStream(of: ReaderSnapshot.self,
                                                            bufferingPolicy: .bufferingNewest(1))
        state.withLock { state in
            state.continuation?.finish()
            state.continuation = continuation
        }
        return stream
    }

    var isActive: Bool { state.withLock { $0.active } }

    /// Reading runs while Point is showing and the sheet is closed. Starting
    /// again forgets old words, which may belong to another page by now.
    func setActive(_ on: Bool) {
        state.withLock { state in
            if on, !state.active { state.tracker.reset() }
            state.active = on
            state.pendingLift = nil
        }
    }

    func setAutoLift(_ on: Bool) {
        state.withLock { $0.autoLift = on }
    }

    /// A word lifted by hand shouldn't lift itself again once the sheet closes.
    func suppress(_ fold: String) {
        state.withLock { $0.tracker.suppress(fold, at: Self.now) }
    }

    /// Where the camera had travelled when a reading began.
    func mark() -> CGVector {
        state.withLock { $0.travelled }
    }

    /// Adds a Vision reading, shifted by any camera motion since `mark`. Words
    /// Orior knows nothing about are dropped first (looked up outside the lock).
    func ingest(_ recognized: [RecognizedWord], imageSize: CGSize, since mark: CGVector = .zero) {
        let recognized = recognized.filter { vocabulary.knows($0.text) }
        publish { state, now in
            let dx = state.travelled.dx - mark.dx, dy = state.travelled.dy - mark.dy
            let moved = recognized.map { RecognizedWord(text: $0.text, quad: $0.quad.offsetBy(dx: dx, dy: dy)) }
            state.imageSize = imageSize
            state.tracker.ingest(moved, at: now)
        }
    }

    /// Moves every word with the camera.
    func shift(by offset: CGVector) {
        publish { state, now in
            state.travelled.dx += offset.dx
            state.travelled.dy += offset.dy
            state.tracker.shift(by: offset, at: now)
        }
    }

    private func publish(_ change: (inout State, TimeInterval) -> Void) {
        let now = Self.now
        let (snapshot, continuation) = state.withLock { state -> (ReaderSnapshot?, AsyncStream<ReaderSnapshot>.Continuation?) in
            guard state.active else { return (nil, nil) }
            change(&state, now)
            if state.autoLift, state.pendingLift == nil {
                state.pendingLift = state.tracker.liftCandidate(at: now)
            }
            let snapshot = ReaderSnapshot(words: state.tracker.confirmed, imageSize: state.imageSize,
                                          lift: state.pendingLift)
            return (snapshot, state.continuation)
        }
        if let snapshot { continuation?.yield(snapshot) }
    }
}
