/// Screens pushed onto the navigation stack above Point.
/// (Explore opens full screen over whatever opened it instead, so closing it
/// returns there.)
enum Route: Hashable {
    case search
    case saved
    case settings
    case sources
}
