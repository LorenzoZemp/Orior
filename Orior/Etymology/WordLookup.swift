import Foundation

/// Turns a word as written ("Salaries", "Told", "colour,") into the dictionary
/// headwords to show, main sense first.
///
/// Candidates, in order: the word itself, its irregular lemma from Wiktionary's
/// form-of entries ("geese" → "goose", "did" → "do"), then regular endings
/// removed, twice ("settings" → "setting" → "set").
///
/// - A lowercase headword, or one spelled exactly as written, beats a capitalised
///   one: "did" is the verb, not the acronym DID; "Paris" stays Paris.
/// - If the first match has no ancestors but a later candidate does, the later one
///   wins ("asked" → "ask", rather than a dialect "asked" with no etymology). Only
///   real words (3+ letters) can win this way, so "gas" never becomes "ga".
///
/// This is deterministic and offline. NaturalLanguage's lemmatiser was the
/// original plan, but on iOS it returns no lemma for a lone word (and often none
/// at all in Simulator). Mirrors `lookup()` in the pipeline's report.py.
nonisolated struct WordLookup: Sendable {
    let store: EtymologyStore

    /// Headwords for `word`, ordered for display. Empty when the word isn't in
    /// the database, which the sheet shows as "Origin unknown".
    func headwords(for word: String) -> [Term] {
        let written = word.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        let fold = written.etymologyFold
        guard !fold.isEmpty else { return [] }

        for exactOnly in [true, false] {
            var first: [Term]?
            for candidate in candidates(for: fold) {
                var matches = (try? store.headwords(folded: candidate)) ?? []
                if exactOnly {
                    matches = matches.filter { $0.form == $0.form.lowercased() || $0.form == written }
                }
                guard let main = matches.first else { continue }
                let rooted = (try? store.hasAncestors(main.id)) ?? false
                if rooted, first == nil || candidate.count >= 3 {
                    return ordered(matches, for: written)
                }
                if first == nil { first = matches }
            }
            if let first { return ordered(first, for: written) }
        }
        return []
    }

    private func candidates(for fold: String) -> [String] {
        var list = [fold]
        if let irregular = try? store.irregularLemma(folded: fold) { list.append(irregular) }
        for word in list {
            for once in Inflection.candidates(for: word) {
                list.append(once)
                list += Inflection.candidates(for: once)
            }
        }
        var seen = Set<String>()
        return list.filter { seen.insert($0).inserted }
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
