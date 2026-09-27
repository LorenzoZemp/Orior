import SwiftData
import SwiftUI

@main
struct OriorApp: App {
    @State private var model = AppModel()
    private let container: ModelContainer

    init() {
        // UI tests start from an empty, throwaway library each run.
        let inMemory = ProcessInfo.processInfo.arguments.contains("-OriorUITestMode")
        do {
            container = try LibraryContainer.make(inMemory: inMemory)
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
