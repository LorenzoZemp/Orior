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
    /// Explore is open full screen, covering Point (the camera pauses).
    var isExploring = false

    /// Opens the word sheet on a word's senses (homonyms), main sense first.
    func show(_ senses: [Term], written: String, selected: Int = 0, sourceID: String? = nil) {
        sheet = WordSheetItem(written: written, senses: senses, selected: selected, sourceID: sourceID)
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
