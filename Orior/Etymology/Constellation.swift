/// Everything Explore draws for one word.
nonisolated struct Constellation: Hashable, Sendable {
    /// The word first, then each ancestor back to the oldest known root.
    let spine: [Term]
    /// The word's other parts when it was built from pieces: the "un-" beside
    /// "unhappy", whose spine follows "happy".
    let parts: [Term]
    /// Related English words that branch off the spine, closest relatives first.
    let satellites: [Satellite]

    var word: Term { spine[0] }
    /// The oldest ancestor, drawn in gilt. Nil when the word has no ancestors.
    var root: Term? { spine.count > 1 ? spine.last : nil }
}

/// A related word and the spine ancestor it descends from, which Explore
/// connects it to.
nonisolated struct Satellite: Identifiable, Hashable, Sendable {
    let term: Term
    let ancestorID: Int64
    /// The language where its branch left the spine ("Proto-Germanic" for salt
    /// off *seh₂l-), shown as "via Germanic".
    let via: String?

    var id: Int64 { term.id }
}
