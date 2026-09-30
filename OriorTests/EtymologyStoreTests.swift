import Foundation
import Testing
@testable import Orior

/// The store's queries against the real-data fixture.
struct EtymologyStoreTests {
    let store = Fixture.store

    // MARK: Lookup keys

    /// The database is indexed on the pipeline's fold; if Swift folds differently,
    /// search, lookup and saved words silently find nothing.
    @Test func swiftFoldMatchesThePipelineForEveryTerm() throws {
        let rows = try Fixture.formsAndFolds()
        #expect(rows.count > 5_000)
        let mismatches = rows.filter { $0.form.etymologyFold != $0.fold }
        #expect(mismatches.isEmpty, "\(mismatches.prefix(5))")
    }

    /// Saved words store keys; every kind of term must be found again, including
    /// an Anglo-Norman form keyed under Old French and Greek with a final sigma.
    @Test(arguments: ["salary", "halogen", "window"])
    func everySpineTermIsFoundByItsKey(word: String) throws {
        for term in try store.spine(of: Fixture.word(word).id) {
            #expect(try store.term(key: term.key)?.id == term.id, "\(term.key)")
        }
    }

    // MARK: Search

    @Test func searchGivesOneRowPerSpellingMostCommonFirst() throws {
        let results = try store.search(prefix: "Sal")
        let folds = results.map { $0.form.etymologyFold }
        #expect(Set(folds).count == folds.count)
        #expect(folds.contains("salary") && folds.contains("salad") && folds.contains("salt"))
        // After any exact match ("sal" is a word), most common first.
        let rest = results.filter { $0.form.etymologyFold != "sal" }.map(\.frequency)
        #expect(rest == rest.sorted(by: >))
        #expect(results.allSatisfy { $0.isEnglish && $0.flags.contains(.headword) })
    }

    /// The word you typed comes first even when many commoner words share its
    /// prefix ("mater" under material, maternal, …) or wordfreq doesn't know it.
    @Test(arguments: [("salt", 30), ("mater", 1), ("lon", 2)])
    func searchPutsTheExactWordFirst(prefix: String, limit: Int) throws {
        #expect(try store.search(prefix: prefix, limit: limit).first?.form.etymologyFold == prefix)
    }

    @Test func offensiveWordsAreNeverSuggestedButCanBeLookedUp() throws {
        let offensive = try #require(try store.search(prefix: "fap").first)
        #expect(offensive.form == "fap" && offensive.flags.contains(.offensive))
        for prefix in ["f", "fa", "fu", "s", "d"] {
            #expect(try store.search(prefix: prefix).allSatisfy { !$0.flags.contains(.offensive) }, "\(prefix)")
        }
    }

    // MARK: Lineage

    @Test func spineRunsFromTheWordToItsOldestRoot() throws {
        let forms = try store.spine(of: Fixture.word("salary").id).map(\.form)
        #expect(forms.first == "salary")
        #expect(forms.last == "*sḗh₂l")
        let latin = try #require(forms.firstIndex(of: "salārium"))
        #expect(forms.firstIndex(of: "sāl").map { $0 > latin } == true)
    }

    @Test func aWordWithoutAncestorsHasASpineOfOne() throws {
        let martini = try Fixture.word("martini")
        let constellation = try store.constellation(for: martini)
        #expect(constellation.spine == [martini])
        #expect(constellation.root == nil)
        #expect(constellation.satellites.isEmpty)
    }

    @Test func affixedWordsListTheirOtherParts() throws {
        let awesome = try Fixture.word("awesome")
        #expect(try store.parts(of: awesome.id).map(\.form) == ["-some"])
        #expect(try store.spine(of: awesome.id).dropFirst().first?.form == "awe")
    }

    // MARK: Satellites

    @Test func satellitesAreRelatedWordsOffTheSpine() throws {
        let salary = try Fixture.word("salary")
        let constellation = try store.constellation(for: salary)
        let spineIDs = Set(constellation.spine.map(\.id))
        let satellites = constellation.satellites

        #expect(satellites.count == 6)
        #expect(Set(satellites.map(\.term.form)).isSuperset(of: ["sauce", "salad"]))
        for satellite in satellites {
            let term = satellite.term
            #expect(term.isEnglish && term.homonym == 1 && term.form != salary.form)
            #expect(!spineIDs.contains(term.id))
            #expect(term.flags.isDisjoint(with: [.offensive, .properNoun]))
            #expect(!term.form.contains("-") && term.form.first?.isLowercase == true)
            // Each one hangs off an ancestor on this spine (not the word itself).
            #expect(spineIDs.contains(satellite.ancestorID) && satellite.ancestorID != salary.id)
        }
    }

    /// Each satellite names the language its branch passed through: salt leaves
    /// the Proto-Indo-European root through Germanic, not Latin.
    @Test func satellitesNameTheirBranchLanguage() throws {
        let salary = try store.constellation(for: Fixture.word("salary"))
        let root = try #require(salary.root)
        let fromRoot = try store.constellation(for: root).satellites
        let salt = try #require(fromRoot.first { $0.term.form == "salt" })
        #expect(salt.via?.contains("Germanic") == true)
    }

    @Test func satellitesSkipTheWordsOwnCompounds() throws {
        let forms = try store.constellation(for: Fixture.word("mother")).satellites.map(\.term.form)
        #expect(!forms.contains("godmother"))
        #expect(forms.contains("maternal") || forms.contains("matter"))
    }

    /// Re-centring on an ancestor shows the English words descended from it.
    @Test func reCentringOnAnAncestorShowsItsEnglishDescendants() throws {
        let sal = try #require(try store.spine(of: Fixture.word("salary").id).first { $0.form == "sāl" })
        let constellation = try store.constellation(for: sal)
        #expect(constellation.word == sal)
        #expect(constellation.satellites.map(\.term.form).contains("salary"))
    }

    // MARK: Homonyms

    /// Explore can re-centre on English forms that aren't headwords (multi-word
    /// ancestors); their sheet still needs the word itself.
    @Test func aNonHeadwordIsItsOwnOnlySense() throws {
        let almaMater = try #require(try store.term(key: "en:alma mater:1"))
        #expect(try store.homonyms(of: almaMater) == [almaMater])
    }

    @Test func homonymsLeadWithTheMainSense() throws {
        let robots = try store.homonyms(of: Fixture.word("robot"))
        #expect(robots.count > 1)
        #expect(robots.map(\.homonym) == robots.map(\.homonym).sorted())
        #expect(robots.first?.definition?.contains("mechanical") == true)
    }

    // MARK: Origin line

    @Test(arguments: [
        ("muscle", "from Latin, mussel, muscle"),
        ("window", "from Old Norse, window"),
        ("awesome", "from awe + -some"),
        ("donkey", "Origin uncertain"),
        ("martini", "Origin unknown"),
    ])
    func originLine(word: String, expected: String) throws {
        let line = try store.originLine(for: Fixture.word(word))
        #expect(OriginFormatter.text(for: line) == expected)
    }

    @Test(arguments: [("Salt", "salt"), ("A soldier's allowance", "a soldier's allowance"),
                      ("NATO member", "NATO member"), ("a muscle", "a muscle"), ("I think", "I think")])
    func glossesAreSentenceCasedMidLine(gloss: String, expected: String) {
        #expect(OriginFormatter.sentenceCased(gloss) == expected)
    }

    // MARK: Missing data

    /// If the bundled file were missing, screens must read "Origin unknown",
    /// never an error.
    @Test func anEmptyStoreAnswersCalmly() throws {
        let empty = EtymologyStore.empty()
        let salary = try Fixture.word("salary")
        #expect(try empty.search(prefix: "sal").isEmpty)
        #expect(try empty.term(key: salary.key) == nil)
        #expect(try empty.originLine(for: salary) == .unknown)
        #expect(empty.sourceDate() == nil)
    }

    // MARK: Source

    /// Sources and credits names the Wiktionary dump the words came from.
    @Test func sourceDateIsTheDumpDay() throws {
        let date = try #require(store.sourceDate())
        let day = Calendar.current.dateComponents([.year, .month, .day], from: date)
        #expect(day.year == 2026 && day.month == 9 && day.day == 20)
    }
}
