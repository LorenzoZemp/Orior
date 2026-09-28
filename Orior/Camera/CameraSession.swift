@preconcurrency import AVFoundation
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

    /// The locked-on words, fed by camera frames while reading is active.
    nonisolated var reader: WordReader { frames.reader }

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

/// Receives camera frames on the frames queue and feeds the `WordReader`:
/// - about 15 times a second, measures camera motion so locked words follow
///   the page;
/// - about 3 times a second, reads the text again with Vision to find new
///   words and correct the boxes;
/// - twice a second, keeps a small blurred copy for the frozen backdrop.
/// Each kind of work has at most one frame in flight; late frames are dropped.
/// Sample buffers are never stored (that starves the camera's buffer pool); a
/// pixel buffer is only lent to one Vision call at a time.
nonisolated final class FrameReceiver: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, Sendable {
    private struct State {
        var image: CGImage?
        var imageTime = Date.distantPast
        var reading = false
        var readTime = Date.distantPast
        var measuring = false
        var measureTime = Date.distantPast
    }

    let reader = WordReader()
    private let state = Mutex(State())
    private let recognizer = TextRecognizer()
    private let motion = CameraMotion()
    private let readInterval: TimeInterval = 0.3
    private let measureInterval: TimeInterval = 1.0 / 15

    var latest: CGImage? { state.withLock { $0.image } }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let pixels = sampleBuffer.imageBuffer else { return }
        let now = Date.now
        let active = reader.isActive
        let (backdrop, read, measure) = state.withLock { state in
            let backdrop = now.timeIntervalSince(state.imageTime) >= 0.5
            let read = active && !state.reading && now.timeIntervalSince(state.readTime) >= readInterval
            let measure = active && !state.measuring && now.timeIntervalSince(state.measureTime) >= measureInterval
            if backdrop { state.imageTime = now }
            if read { state.reading = true; state.readTime = now }
            if measure { state.measuring = true; state.measureTime = now }
            return (backdrop, read, measure)
        }
        if backdrop, let copy = FrozenFrame.make(from: pixels) {
            state.withLock { $0.image = copy }
        }
        if measure { self.measure(pixels) }
        if read { self.read(pixels) }
    }

    private func measure(_ pixels: CVPixelBuffer) {
        // The pixel buffer is only borrowed for this one measurement.
        nonisolated(unsafe) let borrowed = pixels
        Task {
            if let offset = await motion.offset(in: borrowed) {
                reader.shift(by: offset)
            }
            state.withLock { $0.measuring = false }
        }
    }

    private func read(_ pixels: CVPixelBuffer) {
        let size = CGSize(width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels))
        let mark = reader.mark()
        nonisolated(unsafe) let borrowed = pixels
        Task {
            let words = await recognizer.recognize(borrowed)
            reader.ingest(words, imageSize: size, since: mark)
            state.withLock { $0.reading = false }
        }
    }
}
