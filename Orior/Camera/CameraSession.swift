@preconcurrency import AVFoundation
import CoreImage
import Synchronization

/// Owns the camera: the capture session, its input and the video output.
///
/// An actor running on its own serial queue, because `startRunning()` blocks
/// and AVFoundation expects session changes on one queue, never the main thread.
/// Only Sendable values (a CGImage, a Bool) leave it; the preview layer gets
/// the session through `captureSession`, which AVFoundation allows.
actor CameraSession {
    /// Whether this device has a camera Orior can use (Simulator doesn't).
    nonisolated static var isAvailable: Bool {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil
    }

    private let queue = DispatchSerialQueue(label: "com.lorenzozemp.Orior.camera")
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    /// Handed to the preview layer only; everything else goes through the actor.
    nonisolated(unsafe) let captureSession = AVCaptureSession()
    private let frames = FrameReceiver()
    private var isConfigured = false

    /// The most recent frame, small and upright, for the frozen backdrop.
    nonisolated var latestFrame: CGImage? { frames.latest }

    /// Words read from the camera, about seven times a second while
    /// recognition is on. One consumer only (Point).
    nonisolated var recognizedFrames: AsyncStream<RecognizedFrame> { frames.recognized }

    /// Pause reading while the word sheet is up; the preview keeps running.
    nonisolated func setRecognizing(_ on: Bool) { frames.setRecognizing(on) }

    func start() {
        if !isConfigured { configure() }
        guard isConfigured, !captureSession.isRunning else { return }
        captureSession.startRunning()
    }

    func stop() {
        guard captureSession.isRunning else { return }
        captureSession.stopRunning()
    }

    private func configure() {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device) else { return }
        captureSession.beginConfiguration()
        defer { captureSession.commitConfiguration() }

        // 1080p is plenty for reading print, and light on power.
        captureSession.sessionPreset = .hd1920x1080
        guard captureSession.canAddInput(input) else { return }
        captureSession.addInput(input)

        // Printed text is usually close: favour near focus.
        if (try? device.lockForConfiguration()) != nil {
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            if device.isAutoFocusRangeRestrictionSupported { device.autoFocusRangeRestriction = .near }
            device.unlockForConfiguration()
        }

        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        // iOS 26+ defers outputs by default, which delays the first frames.
        output.isDeferredStartEnabled = false
        output.setSampleBufferDelegate(frames, queue: DispatchQueue(label: "com.lorenzozemp.Orior.frames"))
        guard captureSession.canAddOutput(output) else { return }
        captureSession.addOutput(output)
        // Portrait buffers, so frames match what the reader sees.
        output.connection(with: .video)?.videoRotationAngle = 90
        isConfigured = true
    }
}

/// Receives camera frames on the frames queue. It keeps a small copy twice a
/// second for the frozen backdrop, and, while recognition is on, hands about
/// seven frames a second to Vision, one at a time (late frames are dropped).
/// Sample buffers are never stored, which would starve the camera's buffer pool;
/// a pixel buffer is held only while Vision reads it.
nonisolated final class FrameReceiver: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, Sendable {
    private struct State {
        var image: CGImage?
        var imageTime = Date.distantPast
        var recognizing = false
        var reading = false
        var readTime = Date.distantPast
    }

    private let state = Mutex(State())
    private let context = CIContext()
    private let recognizer = TextRecognizer()
    private let continuation: AsyncStream<RecognizedFrame>.Continuation
    let recognized: AsyncStream<RecognizedFrame>
    /// Long side of the backdrop copy; it's blurred heavily, so small is fine.
    private let backdropSize: CGFloat = 640
    private let readInterval: TimeInterval = 1.0 / 7

    override init() {
        (recognized, continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
        super.init()
    }

    var latest: CGImage? { state.withLock { $0.image } }

    func setRecognizing(_ on: Bool) {
        state.withLock { $0.recognizing = on }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let pixels = sampleBuffer.imageBuffer else { return }
        let now = Date.now
        let (wantsBackdrop, wantsReading) = state.withLock { state in
            let backdrop = now.timeIntervalSince(state.imageTime) >= 0.5
            let read = state.recognizing && !state.reading && now.timeIntervalSince(state.readTime) >= readInterval
            if backdrop { state.imageTime = now }
            if read { state.reading = true; state.readTime = now }
            return (backdrop, read)
        }
        if wantsBackdrop { keepBackdrop(pixels) }
        if wantsReading { read(pixels) }
    }

    private func keepBackdrop(_ pixels: CVPixelBuffer) {
        let image = CIImage(cvPixelBuffer: pixels)
        let scale = backdropSize / max(image.extent.width, image.extent.height)
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let copy = context.createCGImage(small, from: small.extent) else { return }
        state.withLock { $0.image = copy }
    }

    private func read(_ pixels: CVPixelBuffer) {
        let size = CGSize(width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels))
        // The pixel buffer is only borrowed for this one read.
        nonisolated(unsafe) let borrowed = pixels
        Task {
            let words = await recognizer.recognize(borrowed)
            let stillOn = state.withLock { state in
                state.reading = false
                return state.recognizing
            }
            if stillOn { continuation.yield(RecognizedFrame(words: words, imageSize: size)) }
        }
    }
}
