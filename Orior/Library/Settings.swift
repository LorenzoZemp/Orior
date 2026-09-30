/// `@AppStorage` keys for the reader's settings, so every screen reads the
/// same value. The Settings screen (milestone 14) edits them.
///
/// In debug runs any of these can be set from the scheme's launch arguments,
/// e.g. `-floatingConstellation NO`.
enum SettingsKey {
    /// Constellation nodes drift gently (default on). Reduce Motion also stops it.
    static let floatingConstellation = "floatingConstellation"
    /// A single word held steady lifts itself into the sheet (default on).
    static let liftAutomatically = "liftAutomatically"
    /// A light tap when a word lifts (default on).
    static let haptics = "haptics"
    /// System, Light or Dark (an `Appearance` raw value; default system).
    static let appearance = "appearance"
}
