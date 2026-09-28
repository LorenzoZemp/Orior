import CoreGraphics
import Testing
@testable import Orior

/// Locking on to words and lifting one, on synthetic timelines.
struct WordTrackerTests {
    private func word(_ text: String, x: CGFloat, y: CGFloat = 0.5) -> RecognizedWord {
        RecognizedWord(text: text, box: CGRect(x: x, y: y, width: 0.12, height: 0.03))
    }

    @Test func aWordShowsOnceSeenTwiceAndKeepsItsIdentity() {
        var tracker = WordTracker()
        tracker.ingest([word("salary", x: 0.40)], at: 0)
        #expect(tracker.confirmed.isEmpty, "one sighting could be a misread")

        tracker.ingest([word("salary", x: 0.41)], at: 0.3)
        let first = tracker.confirmed
        #expect(first.map(\.text) == ["salary"])

        tracker.ingest([word("salary", x: 0.42)], at: 0.6)
        #expect(tracker.confirmed.map(\.id) == first.map(\.id))
    }

    @Test func aMissedReadingDoesNotMakeAWordFlash() {
        var tracker = WordTracker()
        tracker.ingest([word("salary", x: 0.4)], at: 0)
        tracker.ingest([word("salary", x: 0.4)], at: 0.3)
        tracker.ingest([], at: 0.6)  // Vision missed it once
        #expect(tracker.confirmed.count == 1)
        tracker.ingest([], at: 1.3)  // gone for longer than forgetAfter
        #expect(tracker.confirmed.isEmpty)
    }

    @Test func wordsFollowTheCameraBetweenReadings() {
        var tracker = WordTracker()
        tracker.ingest([word("salary", x: 0.4)], at: 0)
        tracker.ingest([word("salary", x: 0.4)], at: 0.3)
        tracker.shift(by: CGVector(dx: 0.1, dy: -0.05), at: 0.35)
        let box = tracker.confirmed[0].box
        #expect(abs(box.minX - 0.5) < 0.0001 && abs(box.minY - 0.45) < 0.0001)
    }

    @Test func aSingleWordHeldSteadyLiftsAfterHalfASecond() {
        var tracker = WordTracker()
        tracker.ingest([word("salary", x: 0.4)], at: 0)
        tracker.ingest([word("salary", x: 0.4)], at: 0.1)
        #expect(tracker.liftCandidate(at: 0.1) == nil)  // starts the hold
        tracker.ingest([word("salary", x: 0.401)], at: 0.4)
        #expect(tracker.liftCandidate(at: 0.4) == nil)
        tracker.ingest([word("salary", x: 0.402)], at: 0.65)
        #expect(tracker.liftCandidate(at: 0.65)?.text == "salary")
    }

    @Test func noLiftWithSeveralWordsOrAMovingCamera() {
        var tracker = WordTracker()
        let two = [word("salary", x: 0.2), word("soldiers", x: 0.6)]
        for time in stride(from: 0.0, through: 1.5, by: 0.3) {
            tracker.ingest(two, at: time)
            #expect(tracker.liftCandidate(at: time) == nil)
        }

        var moving = WordTracker()
        for (step, time) in stride(from: 0.0, through: 1.5, by: 0.15).enumerated() {
            moving.ingest([word("salary", x: 0.2 + CGFloat(step) * 0.05)], at: time)
            #expect(moving.liftCandidate(at: time) == nil)
        }
    }

    /// After the sheet closes, the same word doesn't lift again until it has
    /// left the frame.
    @Test func aLiftedWordWaitsUntilItHasLeftTheFrame() {
        var tracker = WordTracker()
        var time = 0.0
        func hold(until end: Double) -> TrackedWord? {
            var lifted: TrackedWord?
            while time <= end {
                tracker.ingest([word("salary", x: 0.4)], at: time)
                lifted = lifted ?? tracker.liftCandidate(at: time)
                time += 0.1
            }
            return lifted
        }
        #expect(hold(until: 1.0) != nil)
        #expect(hold(until: 3.0) == nil, "still in view: suppressed")

        // Out of view long enough to be forgotten and released…
        while time <= 5.0 {
            tracker.ingest([], at: time)
            _ = tracker.liftCandidate(at: time)
            time += 0.1
        }
        // …so pointing at it again lifts it again.
        #expect(hold(until: 6.5) != nil)
    }
}

/// Image registration reports which way the page moved.
@MainActor
struct CameraMotionTests {
    @Test func reportsThePageMovingRightAndDown() async throws {
        let page = try #require(StillFrame.page())
        let shifted = try #require(Self.shift(page, right: 30, down: 20))
        let motion = CameraMotion()
        _ = await motion.offset(in: page)
        let offset = try #require(await motion.offset(in: shifted))

        #expect(abs(offset.dx - 30 / CGFloat(page.width)) < 0.004)
        #expect(abs(offset.dy - 20 / CGFloat(page.height)) < 0.004)
    }

    /// The same image with its content moved (top-left coordinates).
    private static func shift(_ image: CGImage, right: CGFloat, down: CGFloat) -> CGImage? {
        guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.setFillColor(CGColor(red: 20 / 255, green: 17 / 255, blue: 16 / 255, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        // Core Graphics' origin is bottom-left, so "down" is negative y.
        context.draw(image, in: CGRect(x: right, y: -down, width: CGFloat(image.width), height: CGFloat(image.height)))
        return context.makeImage()
    }
}
