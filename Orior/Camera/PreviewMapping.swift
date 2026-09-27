import CoreGraphics

/// Maps a word's normalised box in the camera frame onto the screen, where
/// the preview fills the view and crops the overflow (aspect fill).
///
/// The capture buffers are already rotated upright, so this is plain aspect-fill
/// arithmetic; the preview layer's own converter expects unrotated sensor
/// coordinates, which would need an extra rotation to match.
nonisolated enum PreviewMapping {
    static func viewRect(for box: CGRect, imageSize: CGSize, in viewSize: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scale = max(viewSize.width / imageSize.width, viewSize.height / imageSize.height)
        let shown = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let origin = CGPoint(x: (viewSize.width - shown.width) / 2, y: (viewSize.height - shown.height) / 2)
        return CGRect(x: origin.x + box.minX * shown.width, y: origin.y + box.minY * shown.height,
                      width: box.width * shown.width, height: box.height * shown.height)
    }
}
