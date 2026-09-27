/// `@AppStorage` keys for the reader's settings, so every screen reads the
/// same value. The Settings screen (milestone 14) edits them.
///
/// In debug runs any of these can be set from the scheme's launch arguments,
/// e.g. `-floatingConstellation NO`.
enum SettingsKey {
    /// Constellation nodes drift gently (default on). Reduce Motion also stops it.
    static let floatingConstellation = "floatingConstellation"
}
