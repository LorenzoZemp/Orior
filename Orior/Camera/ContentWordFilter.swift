import NaturalLanguage

/// Picks the words worth highlighting from a line of text: nouns, verbs,
/// adjectives and adverbs. "the", "of", "a" and the everyday helper verbs
/// ("is", "were", "had") are skipped.
///
/// Tags the whole line so each word is read in context. When the tagger has no
/// answer (its model can be missing, as in Simulator), a list of function words
/// decides instead. Not thread-safe (its NLTagger isn't): make one per frame.
nonisolated final class ContentWordFilter {
    private let tagger = NLTagger(tagSchemes: [.lexicalClass])

    private static let kept: Set<NLTag> = [.noun, .verb, .adjective, .adverb]

    /// Words that are grammar rather than meaning: helper verbs always, and
    /// the rest whenever the tagger can't tell.
    private static let helpers: Set<String> = [
        "be", "is", "am", "are", "was", "were", "been", "being",
        "have", "has", "had", "having", "do", "does", "did",
        "will", "would", "shall", "should", "can", "could", "may", "might", "must",
        "not",
    ]
    private static let functionWords: Set<String> = helpers.union([
        "a", "an", "the", "this", "that", "these", "those", "some", "any", "each", "every", "no",
        "and", "or", "but", "nor", "so", "yet", "if", "then", "than", "because", "while", "when",
        "where", "whether", "though", "although", "as",
        "of", "in", "on", "at", "to", "for", "from", "by", "with", "about", "into", "onto", "over",
        "under", "up", "down", "out", "off", "through", "between", "after", "before", "during",
        "without", "within", "upon", "against", "among", "via", "per",
        "i", "me", "my", "mine", "you", "your", "yours", "he", "him", "his", "she", "her", "hers",
        "it", "its", "we", "us", "our", "ours", "they", "them", "their", "theirs",
        "who", "whom", "whose", "which", "what", "there", "here",
    ])

    /// The ranges of the content words in `line`.
    func contentWords(in line: String) -> [Range<String.Index>] {
        tagger.string = line
        var ranges: [Range<String.Index>] = []
        tagger.enumerateTags(in: line.startIndex..<line.endIndex, unit: .word, scheme: .lexicalClass,
                             options: [.omitPunctuation, .omitWhitespace]) { tag, range in
            let word = line[range]
            guard word.count >= 2, word.allSatisfy(\.isLetter) else { return true }
            let lower = word.lowercased()
            let isContent: Bool
            if let tag, tag != .otherWord {
                isContent = Self.kept.contains(tag) && !Self.helpers.contains(lower)
            } else {
                isContent = !Self.functionWords.contains(lower)
            }
            if isContent { ranges.append(range) }
            return true
        }
        return ranges
    }
}
