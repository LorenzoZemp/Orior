import CoreGraphics
import CoreVideo
import Vision

/// Measures how far the picture moved since the last frame, so tracked words
/// can follow the page between Vision readings. Uses Vision's stateful
/// translational image registration: far cheaper than reading the text again.
///
/// Not thread-safe: use from one task at a time (the frame receiver keeps one
/// measurement in flight).
nonisolated final class CameraMotion: @unchecked Sendable {
    private var request = TrackTranslationalImageRegistrationRequest()

    /// The page's movement since the previous measured frame, normalised to
    /// the frame (top-left origin): +dx is right, +dy is down.
    func offset(in pixels: sending CVPixelBuffer) async -> CGVector? {
        guard let observation = try? await request.perform(on: pixels, orientation: .up) else { return nil }
        let size = CGSize(width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels))
        return Self.normalised(observation.alignmentTransform, in: size)
    }

    /// Same, for still images (tests).
    func offset(in image: CGImage) async -> CGVector? {
        guard let observation = try? await request.perform(on: image, orientation: .up) else { return nil }
        return Self.normalised(observation.alignmentTransform, in: CGSize(width: image.width, height: image.height))
    }

    /// Vision reports the transform that maps the new frame back onto the old
    /// one, in pixels with a bottom-left origin; the page itself moved the
    /// opposite way.
    static func normalised(_ transform: CGAffineTransform, in size: CGSize) -> CGVector {
        guard size.width > 0, size.height > 0 else { return .zero }
        return CGVector(dx: -transform.tx / size.width, dy: transform.ty / size.height)
    }
}
