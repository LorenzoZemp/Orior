/// Regular English inflections: "salaries" → "salary", "running" → "run".
///
/// `candidates(for:)` guesses possible base forms by stripping common endings;
/// `WordLookup` keeps the first one that is a real headword, so over-guessing is
/// harmless. Irregular forms ("geese" → "goose") come from the database's
/// `inflections` table instead.
///
/// These rules mirror `inflection.py` in the pipeline, which uses them to decide
/// which irregular forms the table needs. Keep the two in step.
nonisolated enum Inflection {
    /// Possible base forms of a folded word, most likely first.
    static func candidates(for word: String) -> [String] {
        var out: [String] = []
        func add(_ stem: some StringProtocol) {
            let stem = String(stem)
            if stem.count >= 2, !out.contains(stem) { out.append(stem) }
        }
        func doubled(_ stem: some StringProtocol) -> Bool {
            let chars = Array(stem)
            return chars.count >= 3 && chars[chars.count - 1] == chars[chars.count - 2]
        }
        let w = word

        if w.hasSuffix("ies") { add(w.dropLast(3) + "y") }
        if w.hasSuffix("es") { add(w.dropLast(2)) }
        if w.hasSuffix("s"), !w.hasSuffix("ss") { add(w.dropLast(1)) }
        if w.hasSuffix("ied") { add(w.dropLast(3) + "y") }
        if w.hasSuffix("ed") {
            add(w.dropLast(2))
            add(w.dropLast(1))
            if doubled(w.dropLast(2)) { add(w.dropLast(3)) }
        }
        if w.hasSuffix("ing") {
            add(w.dropLast(3))
            add(w.dropLast(3) + "e")
            if doubled(w.dropLast(3)) { add(w.dropLast(4)) }
        }
        if w.hasSuffix("ier") { add(w.dropLast(3) + "y") }
        if w.hasSuffix("iest") { add(w.dropLast(4) + "y") }
        if w.hasSuffix("er") {
            add(w.dropLast(2))
            add(w.dropLast(1))
            if doubled(w.dropLast(2)) { add(w.dropLast(3)) }
        }
        if w.hasSuffix("est") {
            add(w.dropLast(3))
            add(w.dropLast(2))
            if doubled(w.dropLast(3)) { add(w.dropLast(4)) }
        }
        return out
    }
}
