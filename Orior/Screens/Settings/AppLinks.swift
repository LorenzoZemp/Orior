import Foundation

/// Where Settings' About links go. Pure and `nonisolated` so tests can build
/// the URLs without the UI.
///
/// Both constants are placeholders until release (milestone 15): the App Store
/// ID only exists once the app is created in App Store Connect.
nonisolated enum AppLinks {
    static let feedbackAddress = "feedback@example.com"
    static let appStoreID = "0000000000"

    /// The marketing version, e.g. "1.0".
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    /// The build number, e.g. "1".
    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    /// Opens the App Store straight on the "Write a Review" page.
    static var reviewURL: URL {
        URL(string: "https://apps.apple.com/app/id\(appStoreID)?action=write-review")!
    }

    /// A feedback email for this copy of the app and this iOS.
    static var feedbackURL: URL {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let system = os.patchVersion == 0
            ? "\(os.majorVersion).\(os.minorVersion)"
            : "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
        return feedbackURL(appVersion: version, build: build, systemVersion: system)
    }

    /// A `mailto:` link with the subject filled in and the versions at the end of
    /// the body, so a bug report says which build it's about. `URLComponents`
    /// percent-encodes the spaces, "·" and line breaks.
    static func feedbackURL(appVersion: String, build: String, systemVersion: String) -> URL {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = feedbackAddress
        components.queryItems = [
            URLQueryItem(name: "subject", value: "Orior feedback"),
            URLQueryItem(name: "body", value: "\n\nOrior \(appVersion) (\(build)) · iOS \(systemVersion)"),
        ]
        return components.url!
    }
}
