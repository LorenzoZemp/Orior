import Foundation
import SwiftData
import Testing
@testable import Orior

/// Recent: every word looked up, newest first, one entry per spelling, capped at 50.
@MainActor
struct RecentWordTests {
    private let context: ModelContext

    init() throws {
        context = ModelContext(try LibraryContainer.make(inMemory: true))
    }

    private func recents() throws -> [RecentWord] {
        try context.fetch(FetchDescriptor<RecentWord>(sortBy: [SortDescriptor(\.lookedUpAt, order: .reverse)]))
    }

    @Test func newestFirstAndOneEntryPerSpelling() throws {
        let salary = try Fixture.word("salary")
        let senses = try Fixture.store.homonyms(of: Fixture.word("bank"))
        try #require(senses.count > 1)

        RecentWord.record(senses[0], in: context)
        RecentWord.record(salary, in: context)
        // Switching to another "bank" replaces the first, and moves it to the top.
        RecentWord.record(senses[1], in: context)

        #expect(try recents().map(\.key) == [senses[1].key, salary.key])
    }

    @Test func keepsTheFiftyNewest() throws {
        let words = try Fixture.store.search(prefix: "s", limit: 60)
        try #require(words.count > RecentWord.limit)
        for word in words {
            RecentWord.record(word, in: context)
        }
        let kept = try recents()
        #expect(kept.count == RecentWord.limit)
        #expect(kept.first?.key == words.last?.key)
    }

    /// Settings and Search both offer Clear; it must empty Recent at once, even
    /// before the context has saved the look-ups.
    @Test func clearAllEmptiesRecent() throws {
        RecentWord.record(try Fixture.word("salary"), in: context)
        RecentWord.record(try Fixture.word("muscle"), in: context)
        RecentWord.clearAll(in: context)
        #expect(try recents().isEmpty)
    }
}
