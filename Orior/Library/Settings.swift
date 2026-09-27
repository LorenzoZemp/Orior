/// `@AppStorage` keys for the reader's settings, so every screen reads the
/// same value. The Settings screen (milestone 14) edits them.
enum SettingsKey {
    /// Constellation nodes drift gently (default on). Reduce Motion also stops it.
    static let floatingConstellation = "floatingConstellation"
}
