import SwiftData

/// Builds the reader's library: two stores in one container, both kept on
/// this device. (iCloud sync waits for a paid developer account; when it
/// comes, the saved-words store gets `cloudKitDatabase: .automatic` behind
/// the Settings toggle.)
///
/// Tests build it the same way (in memory): SwiftData dislikes one process
/// holding differently shaped models of the same classes.
enum LibraryContainer {
    static func make(inMemory: Bool) throws -> ModelContainer {
        let recents = ModelConfiguration("Recents", schema: Schema([RecentWord.self]),
                                         isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        let saved = ModelConfiguration("Saved", schema: Schema([SavedWord.self]),
                                       isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        return try ModelContainer(for: Schema([RecentWord.self, SavedWord.self]), configurations: recents, saved)
    }
}
