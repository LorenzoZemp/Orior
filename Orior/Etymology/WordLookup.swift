import Foundation

/// Turns a word as written ("Salaries", "Geese,", "Bank") into the dictionary
/// headwords to show, main sense first.
///
/// Tried in order, stopping at the first that finds a headword:
/// 1. the spelling as written ("running" has its own entry);
/// 2. Wiktionary's irregular forms ("geese" → "goose");
/// 3. regular endings removed ("salaries" → "salary").
///
/// This is deterministic and offline. NaturalLanguage's lemmatiser was the
/// original plan, but on iOS it returns no lemma for a lone word (and often
/// none at all in Simulator), so lookups would have failed at random.
nonisolated struct WordLookup: Sendable {
    let store: EtymologyStore

    /// Headwords for `word`, ordered for display. Empty when the word isn't in
    /// the database, which the sheet shows as "Origin unknown".
    func headwords(for word: String) -> [Term] {
        let written = word.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        let fold = written.etymologyFold
        guard !fold.isEmpty else { return [] }

        var lemmas = [fold]
        if let irregular = try? store.irregularLemma(folded: fold) { lemmas.append(irregular) }
        lemmas += Inflection.candidates(for: fold)

        for lemma in lemmas {
            let matches = (try? store.headwords(folded: lemma)) ?? []
            if !matches.isEmpty { return ordered(matches, for: written) }
        }
        return []
    }

    /// Lowercase spellings first: a capital usually just starts a sentence
    /// ("Bank" → the bank), unless only a capitalised word exists ("London").
    /// Then a spelling matching what was written, then the database's homonym order.
    private func ordered(_ terms: [Term], for written: String) -> [Term] {
        let lower = written.lowercased()
        func priority(_ term: Term) -> Int {
            if term.form == lower { return 0 }
            if term.form == written { return 1 }
            return 2
        }
        return terms.enumerated()
            .sorted { (priority($0.element), $0.offset) < (priority($1.element), $1.offset) }
            .map(\.element)
    }
}
