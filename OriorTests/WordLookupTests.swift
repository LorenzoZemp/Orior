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
