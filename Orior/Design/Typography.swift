import SwiftUI

/// Orior's six type styles. New York (`.serif`) for everything you read,
/// SF Pro for everything you operate.
///
/// Each style starts from a system text style and scales it to the design size,
/// so it still grows and shrinks with Dynamic Type. Sizes are the Large (default)
/// values from the design system.
enum OriorTextStyle {
    case headword   // New York 40/44 semibold
    case title      // New York 28/34 semibold
    case nodeForm   // New York 20/26 semibold
    case body       // New York 17/24 regular
    case label      // SF Pro 13/18 semibold, uppercase, tracked
    case caption    // SF Pro 12/16 regular

    var font: Font {
        switch self {
        case .headword:
            // Large Title is 34pt at the default size; scale it up to 40.
            .system(.largeTitle, design: .serif, weight: .semibold).scaled(by: 40.0 / 34.0)
        case .title:
            .system(.title, design: .serif, weight: .semibold)
        case .nodeForm:
            .system(.title3, design: .serif, weight: .semibold)
        case .body:
            .system(.body, design: .serif)
        case .label:
            .system(.footnote, weight: .semibold)
        case .caption:
            .system(.caption)
        }
    }

    /// Line height as a multiple of the point size, so it scales with the font.
    var lineHeightFactor: CGFloat {
        switch self {
        case .headword: 44.0 / 40.0
        case .title: 34.0 / 28.0
        case .nodeForm: 26.0 / 20.0
        case .body: 24.0 / 17.0
        case .label: 18.0 / 13.0
        case .caption: 16.0 / 12.0
        }
    }

    /// Only the small `label` style is uppercase and tracked (0.06em of 13pt).
    var tracking: CGFloat { self == .label ? 0.78 : 0 }
    var isUppercase: Bool { self == .label }
}

private struct OriorTextStyleModifier: ViewModifier {
    let style: OriorTextStyle

    func body(content: Content) -> some View {
        content
            .font(style.font)
            .lineHeight(.multiple(factor: style.lineHeightFactor))
            .tracking(style.tracking)
            .textCase(style.isUppercase ? .uppercase : nil)
    }
}

extension View {
    /// Applies one of Orior's type styles: `.oriorText(.headword)`.
    func oriorText(_ style: OriorTextStyle) -> some View {
        modifier(OriorTextStyleModifier(style: style))
    }
}
