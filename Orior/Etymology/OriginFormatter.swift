import Foundation

/// The one-line origin shown under a word in Search, Recent and Saved.
nonisolated enum OriginLine: Hashable, Sendable {
    /// The oldest attested ancestor: "from Latin, a muscle".
    case from(language: String, form: String, gloss: String?)
    /// A word built from pieces: "from awe + -some".
    case parts([String])
    /// Wiktionary says the origin is unknown or uncertain.
    case uncertain
    /// No etymology in the data.
    case unknown
}

nonisolated enum OriginFormatter {
    static func text(for line: OriginLine) -> String {
        switch line {
        case let .from(language, form, gloss):
            if let gloss, !gloss.isEmpty {
                String(localized: "from \(language), \(gloss)")
            } else {
                String(localized: "from \(language) \(form)")
            }
        case let .parts(parts):
            String(localized: "from \(parts.joined(separator: " + "))")
        case .uncertain:
            String(localized: "Origin uncertain")
        case .unknown:
            String(localized: "Origin unknown")
        }
    }

    /// Wiktionary glosses often start with a capital ("Salt", "A soldier's
    /// allowance"); mid-sentence they read better lowercased. Acronyms and "I"
    /// keep theirs; the store skips proper nouns.
    static func sentenceCased(_ gloss: String) -> String {
        let firstWord = gloss.prefix { !$0.isWhitespace && $0 != "," }
        guard let first = firstWord.first, first.isUppercase,
              firstWord.dropFirst().allSatisfy({ !$0.isUppercase }),
              firstWord != "I" else { return gloss }
        return first.lowercased() + gloss.dropFirst()
    }
}
