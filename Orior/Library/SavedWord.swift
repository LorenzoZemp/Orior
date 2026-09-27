import Foundation
import SwiftData

/// A word the reader saved, kept on this device.
///
/// Built ready for iCloud sync later: CloudKit can't enforce uniqueness, so
/// `unique` drops repeats when reading and unsaving removes every copy, and
/// every attribute has a default, as CloudKit requires.
@Model
final class SavedWord {
    /// The term's stable key ("en:salary:1"); ids change on every database rebuild.
    var key: String = ""
    /// The word as shown, so a saved word still reads sensibly if a future
    /// database no longer has its key.
    var form: String = ""
    var savedAt: Date = Date.now

    init(key: String, form: String, savedAt: Date = .now) {
        self.key = key
        self.form = form
        self.savedAt = savedAt
    }

    /// Saves the term, or unsaves it (every copy) if it's already saved.
    static func toggle(_ term: Term, in context: ModelContext) {
        let key = term.key
        let copies = (try? context.fetch(FetchDescriptor<SavedWord>(predicate: #Predicate { $0.key == key }))) ?? []
        if copies.isEmpty {
            context.insert(SavedWord(key: term.key, form: term.form))
        } else {
            copies.forEach(context.delete)
        }
    }

    /// The first copy of each key, keeping the given order.
    static func unique(_ words: [SavedWord]) -> [SavedWord] {
        var seen = Set<String>()
        return words.filter { seen.insert($0.key).inserted }
    }
}
