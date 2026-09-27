import NaturalLanguage

/// Picks the words worth highlighting from a line of text: nouns, verbs,
/// adjectives and adverbs. "the", "of", "a" and the everyday helper verbs
/// ("is", "were", "had") are skipped.
///
/// Tags the whole line so each word is read in context. Not thread-safe (its
/// NLTagger isn't): make one per frame.
nonisolated final class ContentWordFilter {
    private let tagger = NLTagger(tagSchemes: [.lexicalClass])

    private static let kept: Set<NLTag> = [.noun, .verb, .adjective, .adverb]
    /// Verbs that are nearly always grammar rather than meaning.
    private static let helpers: Set<String> = [
        "be", "is", "am", "are", "was", "were", "been", "being",
        "have", "has", "had", "having", "do", "does", "did",
        "will", "would", "shall", "should", "can", "could", "may", "might", "must",
        "not", "n't", "'s", "'re", "'ve", "'ll", "'d",
    ]

    /// The ranges of the content words in `line`.
    func contentWords(in line: String) -> [Range<String.Index>] {
        tagger.string = line
        var ranges: [Range<String.Index>] = []
        tagger.enumerateTags(in: line.startIndex..<line.endIndex, unit: .word, scheme: .lexicalClass,
                             options: [.omitPunctuation, .omitWhitespace, .omitOther]) { tag, range in
            let word = line[range]
            if let tag, Self.kept.contains(tag),
               word.count >= 2, word.allSatisfy(\.isLetter),
               !Self.helpers.contains(word.lowercased()) {
                ranges.append(range)
            }
            return true
        }
        return ranges
    }
}
