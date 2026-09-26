import GRDB

/// One word or ancestral form in the bundled database: English "salary",
/// Latin "salārium", Proto-Indo-European "*sḗh₂l".
///
/// `nonisolated` because terms are plain values read on whatever thread runs
/// the query; the app otherwise defaults to the main actor.
nonisolated struct Term: Identifiable, Hashable, Sendable {
    let id: Int64
    /// Stable across database rebuilds ("en:salary:1", "la:salarium:1").
    /// Saved words store this, never `id`, which changes on every rebuild.
    let key: String
    let form: String
    let lang: String
    let languageName: String
    /// Part of speech, English words only ("noun").
    let partOfSpeech: String?
    /// One-line meaning of a non-English form ("salt money").
    let gloss: String?
    /// One-line definition of an English word.
    let definition: String?
    /// Wiktionary's etymology number, when a spelling has several.
    let etymology: Int
    /// Display order among English words spelled alike (1 is shown first).
    let homonym: Int
    /// wordfreq Zipf value (English only): 7 is "the", 3 is uncommon, 0 unknown.
    let frequency: Double
    let flags: TermFlags
    let originTermID: Int64?

    var isEnglish: Bool { lang == "en" }

    /// The line to show under the form: the definition for English words,
    /// the gloss otherwise.
    var meaning: String? { definition ?? gloss }
}

/// Bits of the `terms.flags` column, written by the pipeline's build stage.
nonisolated struct TermFlags: OptionSet, Hashable, Sendable {
    let rawValue: Int

    /// Offensive, vulgar or derogatory: can be looked up, never suggested.
    static let offensive = TermFlags(rawValue: 1)
    static let properNoun = TermFlags(rawValue: 2)
    static let reconstructed = TermFlags(rawValue: 4)
    /// Wiktionary marks the origin unknown or uncertain.
    static let uncertain = TermFlags(rawValue: 8)
    /// An English word offered in search and lookup.
    static let headword = TermFlags(rawValue: 16)
}

nonisolated extension Term: FetchableRecord {
    /// Columns every term query selects. Queries alias `terms` as `t` and add
    /// `languageJoin` for the language name.
    static let selection = """
        t.id, t.key, t.form, t.lang, lg.name AS language_name, t.pos, t.gloss, t.definition,
        t.etym, t.homonym, t.frequency, t.flags, t.origin_term_id
        """
    static let languageJoin = "JOIN languages lg ON lg.code = t.lang"

    init(row: Row) throws {
        id = row["id"]
        key = row["key"]
        form = row["form"]
        lang = row["lang"]
        languageName = row["language_name"]
        partOfSpeech = row["pos"]
        gloss = row["gloss"]
        definition = row["definition"]
        etymology = row["etym"]
        homonym = row["homonym"]
        frequency = row["frequency"]
        flags = TermFlags(rawValue: row["flags"])
        originTermID = row["origin_term_id"]
    }
}
