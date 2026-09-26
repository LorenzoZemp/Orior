import Foundation

extension String {
    /// The database's lookup form: lowercased, accents removed, leading "*" dropped.
    /// "Salārium" → "salarium", "*sḗh₂l" → "seh₂l", "ἅλς" → "αλσ".
    ///
    /// This must match `fold()` in the Python pipeline exactly, because the
    /// database's `fold` column (and its index) was built with it. A test checks
    /// both agree on every term in the test fixture.
    nonisolated var etymologyFold: String {
        var text = Substring(trimmingCharacters(in: .whitespacesAndNewlines))
        while text.first == "*" { text = text.dropFirst() }

        // Split letters from their accents (NFD), then drop the accents
        // (combining marks). Canonical decomposition, not compatibility, so
        // subscripts like the ₂ in *seh₂l survive.
        var kept = String.UnicodeScalarView()
        for scalar in String(text).decomposedStringWithCanonicalMapping.unicodeScalars
        where scalar.properties.canonicalCombiningClass == .notReordered {
            kept.append(scalar)
        }
        return String(kept).precomposedStringWithCanonicalMapping.caseFolded
    }

    /// Unicode case folding, like Python's `str.casefold()`. Plain lowercasing
    /// keeps a few characters that case folding rewrites ("ß" → "ss", Greek
    /// final "ς" → "σ"), so those are listed explicitly.
    nonisolated private var caseFolded: String {
        var out = ""
        out.reserveCapacity(utf8.count)
        for scalar in unicodeScalars {
            switch scalar.value {
            case 0x13A0...0x13F5:
                // Cherokee folds to its capital letters, so capitals stay as they are…
                out.unicodeScalars.append(scalar)
            case 0xAB70...0xABBF:
                // …and small letters become capitals.
                out.unicodeScalars.append(Unicode.Scalar(scalar.value - 0xAB70 + 0x13A0)!)
            default:
                out += String.caseFoldingExceptions[scalar] ?? scalar.properties.lowercaseMapping
            }
        }
        return out
    }

    nonisolated private static let caseFoldingExceptions: [Unicode.Scalar: String] = [
        "ß": "ss", "ẞ": "ss", "ſ": "s", "µ": "μ", "և": "եւ",
        "ς": "σ", "ϐ": "β", "ϑ": "θ", "ϕ": "φ", "ϖ": "π", "ϰ": "κ", "ϱ": "ρ", "ϵ": "ε",
        "ﬀ": "ff", "ﬁ": "fi", "ﬂ": "fl", "ﬃ": "ffi", "ﬄ": "ffl", "ﬅ": "st", "ﬆ": "st",
    ]
}
