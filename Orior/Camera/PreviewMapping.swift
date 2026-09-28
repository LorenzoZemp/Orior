import CoreGraphics

/// Maps a word's normalised box in an image onto the screen, where the image
/// fills the view and crops the overflow (aspect fill). Used for the debug
/// still page; camera boxes go through the preview layer (`PreviewMapper`),
/// which knows exactly how the preview crops.
nonisolated enum PreviewMapping {
    static func viewPoint(for point: CGPoint, imageSize: CGSize, in viewSize: CGSize) -> CGPoint {
        let rect = viewRect(for: CGRect(origin: point, size: .zero), imageSize: imageSize, in: viewSize)
        return rect.origin
    }

    static func viewRect(for box: CGRect, imageSize: CGSize, in viewSize: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scale = max(viewSize.width / imageSize.width, viewSize.height / imageSize.height)
        let shown = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let origin = CGPoint(x: (viewSize.width - shown.width) / 2, y: (viewSize.height - shown.height) / 2)
        return CGRect(x: origin.x + box.minX * shown.width, y: origin.y + box.minY * shown.height,
                      width: box.width * shown.width, height: box.height * shown.height)
    }
}

/// A word's outline on screen: centre, size along and across its baseline,
/// and the baseline's angle, from its four corners as drawn.
nonisolated struct ScreenWord: Equatable {
    let center: CGPoint
    let size: CGSize
    /// Radians, clockwise from horizontal (screen y points down).
    let angle: Double

    init(topLeft: CGPoint, topRight: CGPoint, bottomRight: CGPoint, bottomLeft: CGPoint) {
        func length(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(b.x - a.x, b.y - a.y) }
        center = CGPoint(x: (topLeft.x + topRight.x + bottomRight.x + bottomLeft.x) / 4,
                         y: (topLeft.y + topRight.y + bottomRight.y + bottomLeft.y) / 4)
        // Average opposite edges: Vision's corners aren't always a perfect rectangle.
        size = CGSize(width: (length(topLeft, topRight) + length(bottomLeft, bottomRight)) / 2,
                      height: (length(topLeft, bottomLeft) + length(topRight, bottomRight)) / 2)
        let baseline = CGPoint(x: (topRight.x - topLeft.x + bottomRight.x - bottomLeft.x) / 2,
                               y: (topRight.y - topLeft.y + bottomRight.y - bottomLeft.y) / 2)
        angle = atan2(baseline.y, baseline.x)
    }

    /// The upright rectangle around it (the lift's zoom source, hit areas).
    var bounds: CGRect {
        let c = cos(angle), s = sin(angle)
        let w = abs(size.width * c) + abs(size.height * s)
        let h = abs(size.width * s) + abs(size.height * c)
        return CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
    }
}
