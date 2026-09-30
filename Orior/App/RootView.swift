import SwiftData
import SwiftUI

/// The navigation stack rooted at Point, plus the word sheet, which can open
/// over any screen.
struct RootView: View {
    @Environment(AppModel.self) private var model
    /// Shared with Point so the sheet can zoom out of the word that was lifted.
    @Namespace private var liftNamespace
    /// Applied once here so every screen, the sheet and Explore follow it.
    @AppStorage(SettingsKey.appearance) private var appearance = Appearance.system

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.path) {
            PointView(liftNamespace: liftNamespace)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .search: SearchView()
                    case .saved: SavedView()
                    case .settings: SettingsView()
                    case .sources: SourcesView()
                    }
                }
        }
        .tint(.ink)
        .sheet(item: $model.sheet) { item in
            // The sheet picks its own detent: medium (large at accessibility
            // text sizes), or fitted when there's nothing to explore.
            WordSheet(item: item)
                .modifier(ZoomFromSource(sourceID: item.sourceID, namespace: liftNamespace))
        }
        .preferredColorScheme(appearance.colorScheme)
    }
}

/// Zooms the sheet out of the lifted word when there is one; otherwise the
/// sheet slides up as usual (from Search and Recent).
private struct ZoomFromSource: ViewModifier {
    let sourceID: String?
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        if let sourceID {
            content.navigationTransition(.zoom(sourceID: sourceID, in: namespace))
        } else {
            content
        }
    }
}
