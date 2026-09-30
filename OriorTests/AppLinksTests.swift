import Foundation
import Testing
@testable import Orior

/// The About links: a broken URL would open nothing, silently.
struct AppLinksTests {
    @Test func feedbackEmailCarriesTheVersionsSafelyEncoded() throws {
        let url = AppLinks.feedbackURL(appVersion: "1.0", build: "7", systemVersion: "27.0.1")
        #expect(url.scheme == "mailto")
        // Spaces, "·" and line breaks must all be percent-encoded, or Mail
        // drops everything after the first one.
        #expect(!url.absoluteString.contains(" "))
        #expect(!url.absoluteString.contains("\n"))

        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.path == AppLinks.feedbackAddress)
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(items["subject"] == "Orior feedback")
        #expect(items["body"] == "\n\nOrior 1.0 (7) · iOS 27.0.1")
    }

    @Test func reviewLinkOpensTheWriteReviewPage() {
        let url = AppLinks.reviewURL.absoluteString
        #expect(url == "https://apps.apple.com/app/id\(AppLinks.appStoreID)?action=write-review")
    }
}
