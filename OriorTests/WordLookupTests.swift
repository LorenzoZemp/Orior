import Testing
@testable import Orior

/// Words as written (on a page, in the search field) → headwords.
struct WordLookupTests {
    let lookup = WordLookup(store: Fixture.store)

    @Test(arguments: [
        ("salary", "salary"),
        ("Salaries", "salary"),       // regular ending
        ("mothers", "mother"),
        ("geese", "goose"),           // irregular, from Wiktionary's form-of entries
        ("Children", "child"),
        ("stars,", "star"),           // punctuation from the page
        ("Bank", "bank"),             // a sentence-initial capital isn't a name
        ("London", "London"),         // …unless only the name exists
        ("did", "do"),                // not the acronym DID
        ("Told", "tell"),             // sentence-initial, not TOLD
        ("asked", "ask"),             // not the dialect "asked", which has no lineage
        ("colour", "colour"),         // British spelling, a headword in its own right
        ("settings", "set"),          // endings removed twice
    ])
    func findsTheHeadword(written: String, expected: String) {
        #expect(lookup.headwords(for: written).first?.form == expected)
    }

    @Test func homonymsComeBackMainSenseFirst() {
        let banks = lookup.headwords(for: "bank").filter { $0.form == "bank" }
        #expect(banks.count > 1)
        #expect(banks.map(\.homonym) == banks.map(\.homonym).sorted())
    }

    @Test(arguments: ["zzzzqx", "", "  ", "—"])
    func unknownWordsFindNothing(written: String) {
        #expect(lookup.headwords(for: written).isEmpty)
    }
}

extension WordLookupTests {
    /// Regional spellings lean on the main entry's lineage.
    @Test func britishSpellingsFollowTheMainEntry() throws {
        let colour = try #require(lookup.headwords(for: "colour").first)
        let spine = try Fixture.store.spine(of: colour.id).map(\.form)
        #expect(spine.starts(with: ["colour", "color"]))
        #expect(spine.count > 3)
    }
}
