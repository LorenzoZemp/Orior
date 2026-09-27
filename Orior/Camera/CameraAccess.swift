@preconcurrency import AVFoundation

/// Where camera permission stands, simplified to what Point shows.
enum CameraAccess: Equatable {
    /// Not asked yet: ask, and show plain paper meanwhile.
    case undetermined
    case granted
    /// Denied or restricted: a calm prompt with Open Settings.
    case denied
    /// No camera (Simulator).
    case unavailable

    static var current: CameraAccess {
        #if DEBUG
        // Screenshots and UI checks: `-OriorCameraAccess denied`.
        if let forced = UserDefaults.standard.string(forKey: "OriorCameraAccess") {
            switch forced {
            case "denied": return .denied
            case "undetermined": return .undetermined
            default: break
            }
        }
        #endif
        guard CameraSession.isAvailable else { return .unavailable }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return .granted
        case .notDetermined: return .undetermined
        default: return .denied
        }
    }

    /// Shows the system prompt (once) and returns the result.
    static func request() async -> CameraAccess {
        await AVCaptureDevice.requestAccess(for: .video) ? .granted : .denied
    }
}
