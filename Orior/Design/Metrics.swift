import CoreGraphics

/// Spacing and corner radii from the design system. Use these names instead of
/// raw numbers so the whole app keeps the same rhythm.
enum Space {
    static let s2: CGFloat = 8
    static let s4: CGFloat = 16   // screen margins, card padding
    static let s6: CGFloat = 24   // tree node gap, sheet padding
    static let s10: CGFloat = 40  // above the headword, between major sections
}

enum Radius {
    static let sm: CGFloat = 10   // chips
    static let md: CGFloat = 20   // cards, nodes, settings groups
    static let lg: CGFloat = 34   // sheets (concentric with the device corners)
}

enum ControlSize {
    static let cameraButton: CGFloat = 56  // GlassButton on the camera
    static let navButton: CGFloat = 44     // GlassButton in nav bars
    static let searchBar: CGFloat = 52
}
