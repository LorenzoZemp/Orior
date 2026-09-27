/// Screens pushed onto the navigation stack above Point.
enum Route: Hashable {
    case search
    /// A word's constellation, by its stable term key.
    case explore(key: String)
}
