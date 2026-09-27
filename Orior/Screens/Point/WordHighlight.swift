import SwiftUI

/// The tappable mark on a recognised word. It sits on real printed paper, so it
/// always uses the light-mode rubric values, whatever the app's theme.
struct WordHighlightStyle: ButtonStyle {
    private static let rubric = Color(red: 142 / 255, green: 42 / 255, blue: 34 / 255)
    private static let rubricSoft = Color(red: 239 / 255, green: 217 / 255, blue: 207 / 255)

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: 6)
        configuration.label
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(pressed ? Self.rubricSoft : Self.rubric.opacity(0.08), in: shape)
            .overlay(shape.strokeBorder(pressed ? Self.rubric : Self.rubric.opacity(0.35),
                                        lineWidth: pressed ? 1.5 : 1))
    }
}
