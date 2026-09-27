import CoreGraphics
import Foundation
import Observation

/// App-wide navigation state: what's pushed, which word the sheet shows, and the
/// frozen camera frame used as a backdrop.
@Observable
final class AppModel {
    var path: [Route] = []
    /// The word shown in the word sheet; nil when the sheet is closed.
    var sheet: WordSheetItem?
    /// The last camera frame, blurred behind Search and Explore. Nil until the
    /// camera exists (milestone 10); backdrops then fall back to plain paper.
    var frozenFrame: CGImage?
    /// A word lifting off the page, drawn over everything while the sheet rises.
    var lift: LiftEvent?

    /// Where to go once the sheet has finished closing.
    private var pendingRoute: Route?

    /// Opens the word sheet on a word's senses (homonyms), main sense first.
    func show(_ senses: [Term], written: String, selected: Int = 0, sourceID: String? = nil) {
        sheet = WordSheetItem(written: written, senses: senses, selected: selected, sourceID: sourceID)
    }

    /// Explore opens full screen from the sheet: close the sheet first, then
    /// push once it's gone, so the two transitions don't fight.
    func explore(_ term: Term) {
        pendingRoute = .explore(key: term.key)
        sheet = nil
    }

    func sheetDidDismiss() {
        if let route = pendingRoute {
            path.append(route)
            pendingRoute = nil
        }
    }
}

/// What the word sheet shows: every sense of one spelling, and which is selected.
struct WordSheetItem: Identifiable {
    let id = UUID()
    /// The word as the reader saw or typed it; shown when there's no data.
    let written: String
    let senses: [Term]
    let selected: Int
    /// The on-screen word the sheet zooms out of (camera lifts only).
    let sourceID: String?
}

/// A word being lifted off the page: its text and where it sat on screen.
struct LiftEvent: Identifiable {
    let id = UUID()
    let text: String
    let frame: CGRect
}
