import CoreImage
import CoreVideo

/// Makes the frozen backdrop: a small copy of a camera frame, blurred once
/// here so the screens that show it don't blur a full-screen image on every
/// frame of their transitions.
nonisolated enum FrozenFrame {
    private static let context = CIContext()
    /// Long side of the copy; it's blurred heavily, so small is fine.
    private static let size: CGFloat = 480

    static func make(from pixels: CVPixelBuffer) -> CGImage? {
        make(from: CIImage(cvPixelBuffer: pixels))
    }

    static func make(from image: CGImage) -> CGImage? {
        make(from: CIImage(cgImage: image))
    }

    private static func make(from image: CIImage) -> CGImage? {
        let scale = size / max(image.extent.width, image.extent.height)
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        // Clamp so the blur doesn't fade to transparent at the edges.
        let blurred = small.clampedToExtent().applyingGaussianBlur(sigma: 14).cropped(to: small.extent)
        return context.createCGImage(blurred, from: small.extent)
    }
}
