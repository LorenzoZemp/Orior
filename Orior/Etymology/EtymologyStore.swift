import Foundation
import GRDB
import SwiftUI

/// Read-only access to the bundled etymology database (`Etymology.sqlite`).
///
/// Every query here takes well under a millisecond, so they're plain synchronous
/// calls: no async plumbing for the views. The class is `Sendable` because GRDB's
/// `DatabaseQueue` serialises access itself, so the store can also be used off the
/// main actor (the camera pipeline will).
nonisolated final class EtymologyStore: Sendable {
    private let database: DatabaseQueue

    /// Opens a database file read-only. Tests pass the small fixture database.
    init(url: URL) throws {
        var configuration = Configuration()
        configuration.readonly = true
        configuration.label = "Etymology"
        database = try DatabaseQueue(path: url.path, configuration: configuration)
    }

    private init(database: DatabaseQueue) {
        self.database = database
    }

    /// The database shipped in the app bundle, opened once.
    static let bundled: EtymologyStore = {
        if let url = Bundle.main.url(forResource: "Etymology", withExtension: "sqlite"),
           let store = try? EtymologyStore(url: url) {
            return store
        }
        // Missing data must never surface as an error: an empty store makes every
        // word read "Origin unknown".
        return .empty()
    }()

    /// An in-memory store with the right tables and no rows.
    static func empty() -> EtymologyStore {
        let queue = try! DatabaseQueue()
        try! queue.write { db in
            try db.execute(sql: """
                CREATE TABLE languages(code TEXT PRIMARY KEY, name TEXT NOT NULL, reconstructed INTEGER NOT NULL);
                CREATE TABLE terms(id INTEGER PRIMARY KEY, key TEXT NOT NULL, form TEXT NOT NULL, fold TEXT NOT NULL,
                  lang TEXT NOT NULL, pos TEXT, gloss TEXT, definition TEXT, etym INTEGER NOT NULL DEFAULT 1,
                  homonym INTEGER NOT NULL DEFAULT 1, frequency REAL NOT NULL DEFAULT 0,
                  flags INTEGER NOT NULL DEFAULT 0, origin_term_id INTEGER);
                CREATE TABLE links(child_id INTEGER NOT NULL, parent_id INTEGER NOT NULL, relation INTEGER NOT NULL,
                  is_base INTEGER NOT NULL, ord INTEGER NOT NULL, PRIMARY KEY(child_id, parent_id)) WITHOUT ROWID;
                CREATE TABLE inflections(fold TEXT PRIMARY KEY, lemma TEXT NOT NULL) WITHOUT ROWID;
                CREATE INDEX terms_common ON terms(frequency DESC, fold)
                  WHERE lang = 'en' AND flags & 16 AND homonym = 1 AND frequency > 0;
                """)
        }
        return EtymologyStore(database: queue)
    }

    // MARK: - Finding words

    /// As-you-type search: English headwords starting with `prefix`, the exact
    /// word first, then the most common; one row per spelling. Offensive words
    /// only appear on an exact match.
    func search(prefix: String, limit: Int = 30) throws -> [Term] {
        let fold = prefix.etymologyFold
        guard !fold.isEmpty else { return [] }
        // U+10FFFF sorts after any character, so [fold, fold + U+10FFFF) is every
        // word that starts with `fold`.
        let arguments: StatementArguments = ["fold": fold, "end": fold + "\u{10FFFF}", "limit": limit * 2]
        return try database.read { db in
            // The word exactly as typed, however rare: it always leads.
            var terms = try Term.fetchAll(db, sql: """
                SELECT \(Term.selection) FROM terms t \(Term.languageJoin)
                WHERE t.lang = 'en' AND t.fold = :fold AND t.flags & 16 AND t.homonym = 1
                ORDER BY t.frequency DESC
                """, arguments: arguments)
            // Common words: walk the frequency-ordered index and stop after enough
            // matches, so even "s" is instant.
            terms += try Term.fetchAll(db, sql: """
                SELECT \(Term.selection) FROM terms t INDEXED BY terms_common \(Term.languageJoin)
                WHERE t.lang = 'en' AND t.flags & 16 AND t.homonym = 1 AND t.frequency > 0
                  AND t.fold >= :fold AND t.fold < :end AND (t.flags & 1 = 0 OR t.fold = :fold)
                ORDER BY t.frequency DESC
                LIMIT :limit
                """, arguments: arguments)
            // Rare words (unknown frequency) fill any remaining room; a longer prefix
            // narrows the range, so this stays quick too.
            if Set(terms.map { $0.form.etymologyFold }).count < limit {
                terms += try Term.fetchAll(db, sql: """
                    SELECT \(Term.selection) FROM terms t \(Term.languageJoin)
                    WHERE t.lang = 'en' AND t.fold >= :fold AND t.fold < :end
                      AND t.flags & 16 AND t.homonym = 1 AND t.frequency = 0
                      AND (t.flags & 1 = 0 OR t.fold = :fold)
                    ORDER BY length(t.fold), t.fold
                    LIMIT :limit
                    """, arguments: arguments)
            }
            // One row per spelling ("London" and "london" fold alike): keep the
            // first, which is the exact match or the more common.
            var seen = Set<String>()
            return Array(terms.filter { seen.insert($0.form.etymologyFold).inserted }.prefix(limit))
        }
    }

    /// The headword an irregular form belongs to, from Wiktionary's form-of
    /// entries: "geese" → "goose". Regular endings are undone by `Inflection`.
    func irregularLemma(folded fold: String) throws -> String? {
        try database.read { db in
            try String.fetchOne(db, sql: "SELECT lemma FROM inflections WHERE fold = ?", arguments: [fold])
        }
    }

    /// Whether the term has any recorded ancestor.
    func hasAncestors(_ termID: Int64) throws -> Bool {
        try database.read { db in
            try Bool.fetchOne(db, sql: "SELECT EXISTS(SELECT 1 FROM links WHERE child_id = ?)", arguments: [termID]) ?? false
        }
    }

    /// English headwords with exactly this folded spelling, in homonym order.
    /// "bank" returns the river bank, the money bank, …; capitalised spellings
    /// ("Bank") are included and ordered by `WordLookup`.
    func headwords(folded fold: String) throws -> [Term] {
        try database.read { db in
            try Term.fetchAll(db, sql: """
                SELECT \(Term.selection) FROM terms t \(Term.languageJoin)
                WHERE t.lang = 'en' AND t.fold = ? AND t.flags & 16
                ORDER BY t.homonym, t.id
                """, arguments: [fold])
        }
    }

    /// Every English headword spelled exactly like `term`, main sense first.
    /// The word sheet shows a switch only when there's more than one.
    /// Other terms (ancestors, English forms that aren't headwords) are their
    /// own only sense.
    func homonyms(of term: Term) throws -> [Term] {
        guard term.isEnglish, term.flags.contains(.headword) else { return [term] }
        return try database.read { db in
            try Term.fetchAll(db, sql: """
                SELECT \(Term.selection) FROM terms t \(Term.languageJoin)
                WHERE t.lang = 'en' AND t.fold = ? AND t.form = ? AND t.flags & 16
                ORDER BY t.homonym
                """, arguments: [term.form.etymologyFold, term.form])
        }
    }

    func term(id: Int64) throws -> Term? {
        try database.read { db in
            try Term.fetchOne(db, sql: "SELECT \(Term.selection) FROM terms t \(Term.languageJoin) WHERE t.id = ?",
                              arguments: [id])
        }
    }

    /// Finds a saved word again after a database rebuild. Keys look like
    /// "la:salarium:1" (language, dictionary page title, etymology number).
    func term(key: String) throws -> Term? {
        guard let firstColon = key.firstIndex(of: ":"),
              let lastColon = key.lastIndex(of: ":"), firstColon < lastColon else { return nil }
        let word = key[key.index(after: firstColon)..<lastColon]
        return try database.read { db in
            // The key's language can differ from the term's display language
            // (Anglo-Norman forms live on Old French pages), so match on fold and
            // key; SQLite skip-scans the (lang, fold) index for this.
            try Term.fetchOne(db, sql: """
                SELECT \(Term.selection) FROM terms t \(Term.languageJoin)
                WHERE t.fold = ? AND t.key = ?
                """, arguments: [String(word).etymologyFold, key])
        }
    }

    // MARK: - Lineage

    /// The word, then each ancestor back to the oldest known root.
    func spine(of termID: Int64) throws -> [Term] {
        try database.read { db in try Self.spine(of: termID, in: db) }
    }

    /// The other pieces of a word built from parts ("un-" for "unhappy").
    func parts(of termID: Int64) throws -> [Term] {
        try database.read { db in try Self.parts(of: termID, in: db, includeBase: false) }
    }

    /// Spine, parts and satellites for Explore, in one read.
    func constellation(for term: Term, satelliteLimit: Int = 6) throws -> Constellation {
        try database.read { db in
            let spine = try Self.spine(of: term.id, in: db)
            return Constellation(
                spine: spine,
                parts: try Self.parts(of: term.id, in: db, includeBase: false),
                satellites: try Self.satellites(of: spine, in: db, limit: satelliteLimit)
            )
        }
    }

    /// The one-line origin for lists: the oldest attested ancestor, else the parts
    /// the word was built from, else what Wiktionary says about its origin.
    func originLine(for term: Term) throws -> OriginLine {
        try database.read { db in
            if let originID = term.originTermID,
               let origin = try Term.fetchOne(db, sql: "SELECT \(Term.selection) FROM terms t \(Term.languageJoin) WHERE t.id = ?",
                                              arguments: [originID]) {
                return Self.fromLine(origin)
            }
            let parents = try Self.parts(of: term.id, in: db, includeBase: true)
            if parents.count > 1 || parents.first?.isEnglish == true {
                return .parts(parents.map(\.form))
            }
            if let parent = parents.first {
                // Only reconstructed ancestors: still better than "unknown".
                return Self.fromLine(parent)
            }
            return term.flags.contains(.uncertain) ? .uncertain : .unknown
        }
    }

    // MARK: - Source

    /// The day of the Wiktionary dump this database was built from, for Sources
    /// and credits. Nil for the empty fallback store, which has no `meta` table.
    func sourceDate() -> Date? {
        let text = try? database.read { db in
            try String.fetchOne(db, sql: "SELECT value FROM meta WHERE key = 'source_dump_date'")
        }
        // Stored as "2026-09-20". Built from calendar parts rather than parsed as
        // UTC, so the day shown can't slip to the 19th west of Greenwich.
        let parts = text?.split(separator: "-").compactMap { Int($0) } ?? []
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    // MARK: - Queries (run inside a read)

    private static func fromLine(_ origin: Term) -> OriginLine {
        let gloss = origin.meaning.map { origin.flags.contains(.properNoun) ? $0 : OriginFormatter.sentenceCased($0) }
        return .from(language: origin.languageName, form: origin.form, gloss: gloss)
    }

    private static func spine(of termID: Int64, in db: Database) throws -> [Term] {
        try Term.fetchAll(db, sql: """
            WITH RECURSIVE spine(id, depth) AS (
              SELECT ?, 0
              UNION
              SELECT l.parent_id, s.depth + 1 FROM links l JOIN spine s ON l.child_id = s.id
              WHERE l.is_base = 1 AND s.depth < 30
            )
            SELECT \(Term.selection) FROM spine s JOIN terms t ON t.id = s.id \(Term.languageJoin)
            ORDER BY s.depth
            """, arguments: [termID])
    }

    private static func parts(of termID: Int64, in db: Database, includeBase: Bool) throws -> [Term] {
        try Term.fetchAll(db, sql: """
            SELECT \(Term.selection) FROM links l JOIN terms t ON t.id = l.parent_id \(Term.languageJoin)
            WHERE l.child_id = ? AND (? OR l.is_base = 0)
            ORDER BY l.ord
            """, arguments: [termID, includeBase])
    }

    /// Related English words that branch off the spine.
    ///
    /// Walks *down* from each spine ancestor through base links, stopping at the
    /// first English word reached, and never back into the word's own spine (what
    /// branches there is the word's own family: "godmother" for "mother"). Middle
    /// and Old English ancestors aren't starting points for the same reason.
    /// Each satellite also records the language its branch passed through ("via
    /// Greek" for halogen off Proto-Indo-European *seh₂l-), or the ancestor's own
    /// language when it came straight into English.
    /// Skips the word's own homonyms, names, offensive words, hyphenated forms and
    /// affixes, and words too rare for wordfreq; only each spelling's main sense
    /// counts ("cellar" the room, not the salt-cellar homonym). Closest relatives
    /// come first, then the most common. Mirrors `satellites()` in the pipeline's
    /// report.py.
    private static func satellites(of spine: [Term], in db: Database, limit: Int) throws -> [Satellite] {
        guard let word = spine.first else { return [] }
        // Starting points and their distance from the word. An English word
        // doesn't start from itself (that finds its derivatives); a re-centred
        // ancestor like Latin "sāl" does.
        let starts = spine.enumerated().filter { index, term in
            (index > 0 || !word.isEnglish) && term.lang != "enm" && term.lang != "ang"
        }
        guard !starts.isEmpty else { return [] }

        let startValues = starts.map { _ in "(?, ?)" }.joined(separator: ", ")
        let spineList = spine.map { _ in "?" }.joined(separator: ", ")
        var arguments = StatementArguments()
        for (index, term) in starts { arguments += [term.id, index] }
        arguments += StatementArguments(spine.map(\.id))
        arguments += [word.form.etymologyFold]
        arguments += StatementArguments(spine.map(\.id))
        arguments += [limit]

        let rows = try Row.fetchAll(db, sql: """
            WITH RECURSIVE starts(id, rank) AS (VALUES \(startValues)),
            down(id, rank, depth, start_lang, via) AS (
              SELECT s.id, s.rank, 0, a.lang, NULL FROM starts s JOIN terms a ON a.id = s.id
              UNION
              SELECT l.child_id, d.rank, d.depth + 1, d.start_lang,
                     -- The branch language: the first step outside the ancestor's
                     -- own language and English's line ("salt" via Proto-Germanic).
                     coalesce(d.via, CASE WHEN c.lang NOT IN (d.start_lang, 'en', 'enm', 'ang') THEN c.lang END)
              FROM links l JOIN down d ON l.parent_id = d.id JOIN terms p ON p.id = d.id
              JOIN terms c ON c.id = l.child_id
              WHERE l.is_base = 1 AND d.depth < 10 AND (p.lang != 'en' OR d.depth = 0)
                AND l.child_id NOT IN (\(spineList))
            )
            SELECT \(Term.selection), min(d.rank) AS rank,
                   (SELECT name FROM languages WHERE code = coalesce(d.via, d.start_lang)) AS via_name
            FROM down d JOIN terms t ON t.id = d.id \(Term.languageJoin)
            WHERE t.lang = 'en' AND t.flags & 16 AND t.flags & 3 = 0 AND t.frequency >= 1
              AND t.homonym = 1 AND t.fold != ?
              AND t.id NOT IN (\(spineList))
              AND t.form NOT GLOB '*[-'' ./]*' AND t.form GLOB '[a-z]*' AND length(t.form) > 2
            GROUP BY t.form
            ORDER BY rank, t.frequency DESC
            LIMIT ?
            """, arguments: arguments)
        return try rows.map { row in
            let rank: Int = row["rank"]
            // SQLite takes bare columns (via_name) from the row that won min(rank).
            return Satellite(term: try Term(row: row), ancestorID: spine[rank].id, via: row["via_name"])
        }
    }
}

extension EnvironmentValues {
    /// The etymology database. Views read it with `@Environment(\.etymologyStore)`.
    @Entry var etymologyStore: EtymologyStore = .bundled
}
