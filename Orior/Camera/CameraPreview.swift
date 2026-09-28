@preconcurrency import AVFoundation
import SwiftUI

/// The live camera image, filling its space. A `UIViewRepresentable` because
/// SwiftUI has no camera view; the view's own layer is the preview layer.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    /// Given the layer, so word boxes can be mapped exactly as it draws.
    let mapper: PreviewMapper

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        mapper.layer = view.previewLayer
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {
        mapper.layer = view.previewLayer
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}

/// Maps points in the camera frame to where the preview layer draws them.
///
/// Asks the layer itself (`layerPointConverted(fromCaptureDevicePoint:)`), which
/// knows how the preview crops, scales and rotates the camera image; plain
/// aspect-fill arithmetic put boxes above their words on device. The layer
/// fills the screen, so its coordinates are the screen's.
@MainActor
final class PreviewMapper {
    weak var layer: AVCaptureVideoPreviewLayer?

    /// `point`: normalised, top-left origin, in the upright (portrait) frame.
    func viewPoint(for point: CGPoint) -> CGPoint? {
        guard let layer, layer.connection != nil else { return nil }
        return layer.layerPointConverted(fromCaptureDevicePoint: Self.sensorPoint(for: point))
    }

    /// The layer wants points in the camera sensor's own, unrotated landscape
    /// space. Our frames are turned 90° clockwise to portrait, so a portrait
    /// point (x, y) is the sensor point (y, 1 − x).
    nonisolated static func sensorPoint(for point: CGPoint) -> CGPoint {
        CGPoint(x: point.y, y: 1 - point.x)
    }
}
