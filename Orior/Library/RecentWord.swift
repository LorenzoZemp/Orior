import Foundation
import SwiftData

/// A word the reader looked up, shown in Search's Recent list.
///
/// Recents stay on this device (a local-only store). Every attribute has a
/// default so the model also works with CloudKit-style stores later.
@Model
final class RecentWord {
    /// The term's stable key ("en:salary:1"); ids change on every database rebuild.
    var key: String = ""
    /// The word as shown, kept so one spelling appears once however many
    /// homonyms were opened.
    var form: String = ""
    var lookedUpAt: Date = Date.now

    init(key: String, form: String, lookedUpAt: Date = .now) {
        self.key = key
        self.form = form
        self.lookedUpAt = lookedUpAt
    }

    /// Recent keeps at most this many words.
    static let limit = 50

    /// Records a look-up: newest first, one entry per spelling, capped at `limit`.
    static func record(_ term: Term, in context: ModelContext) {
        let form = term.form
        let sameSpelling = FetchDescriptor<RecentWord>(predicate: #Predicate { $0.form == form })
        for old in (try? context.fetch(sameSpelling)) ?? [] {
            context.delete(old)
        }
        context.insert(RecentWord(key: term.key, form: term.form))

        // Trim in memory: `fetchOffset` doesn't reliably account for inserts that
        // haven't been saved yet, and there are never more than 51 rows.
        let newestFirst = FetchDescriptor<RecentWord>(sortBy: [SortDescriptor(\.lookedUpAt, order: .reverse)])
        for extra in ((try? context.fetch(newestFirst)) ?? []).dropFirst(limit) {
            context.delete(extra)
        }
    }

    static func clearAll(in context: ModelContext) {
        // One by one rather than `delete(model:)`: that batch delete skips words
        // the context already holds, so Recent stayed on screen. There are never
        // more than 50.
        for word in (try? context.fetch(FetchDescriptor<RecentWord>())) ?? [] {
            context.delete(word)
        }
    }
}
