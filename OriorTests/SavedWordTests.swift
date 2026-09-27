import Foundation
import SwiftData
import Testing
@testable import Orior

/// Saving toggles; a word stored twice (as iCloud sync can do) reads as one
/// and unsaves as one.
@MainActor
struct SavedWordTests {
    private let context: ModelContext

    init() throws {
        context = ModelContext(try LibraryContainer.make(inMemory: true))
    }

    private func saved() throws -> [SavedWord] {
        try context.fetch(FetchDescriptor<SavedWord>())
    }

    @Test func toggleSavesThenUnsaves() throws {
        let salary = try Fixture.word("salary")
        SavedWord.toggle(salary, in: context)
        #expect(try saved().map(\.key) == [salary.key])
        SavedWord.toggle(salary, in: context)
        #expect(try saved().isEmpty)
    }

    @Test func duplicatesFromSyncReadAsOneAndUnsaveTogether() throws {
        let salary = try Fixture.word("salary")
        // Two devices saved the same word before syncing.
        context.insert(SavedWord(key: salary.key, form: salary.form))
        context.insert(SavedWord(key: salary.key, form: salary.form))
        #expect(SavedWord.unique(try saved()).count == 1)

        SavedWord.toggle(salary, in: context)
        #expect(try saved().isEmpty)
    }
}
