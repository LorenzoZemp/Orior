import SwiftData
import SwiftUI

@main
struct OriorApp: App {
    @State private var model = AppModel()
    private let container: ModelContainer

    init() {
        // UI tests start from an empty, throwaway library each run.
        let inMemory = ProcessInfo.processInfo.arguments.contains("-OriorUITestMode")
        let schema = Schema([RecentWord.self])
        // Recents stay on this device; saved words get their own iCloud-synced
        // configuration in milestone 9.
        let recents = ModelConfiguration("Recents", schema: schema, isStoredInMemoryOnly: inMemory,
                                         cloudKitDatabase: .none)
        do {
            container = try ModelContainer(for: schema, configurations: recents)
        } catch {
            fatalError("Couldn't open the library: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
        }
        .modelContainer(container)
    }
}
