import Foundation
import Synchronization

/// Decides which recognised words deserve a highlight: only words Orior can
/// say something about (a definition or an origin). Misreads like "tresure"
/// and words missing from the data stay unmarked.
///
/// Looks each spelling up once and remembers the answer; safe to call from the
/// camera's background tasks.
nonisolated final class WordVocabulary: Sendable {
    private let store: EtymologyStore
    private let known = Mutex<[String: Bool]>([:])

    init(store: EtymologyStore = .bundled) {
        self.store = store
    }

    func knows(_ word: String) -> Bool {
        let fold = word.etymologyFold
        if let answer = known.withLock({ $0[fold] }) { return answer }
        let senses = WordLookup(store: store).headwords(for: word)
        let answer = senses.contains { term in
            term.definition != nil || ((try? store.hasAncestors(term.id)) ?? false)
        }
        known.withLock { $0[fold] = answer }
        return answer
    }
}
