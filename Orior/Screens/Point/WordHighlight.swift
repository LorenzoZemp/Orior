import SwiftUI

/// Tappable marks over the words Orior has locked on to, placed and tilted
/// exactly over each printed word. Each keeps its identity while its word
/// stays in view, so it glides (and turns) with the page.
struct WordHighlights: View {
    let words: [TrackedWord]
    let screenSize: CGSize
    /// Where a word sits on screen, tilted as printed (from the preview layer,
    /// or the still page).
    let shape: (TrackedWord) -> ScreenWord
    let liftNamespace: Namespace.ID
    let onTap: (TrackedWord) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(words) { word in
                let shape = shape(word)
                Button { onTap(word) } label: {
                    Color.clear.frame(width: shape.size.width + 8, height: shape.size.height + 4)
                }
                .buttonStyle(WordHighlightStyle())
                // Turned to lie along the printed line.
                .rotationEffect(.radians(shape.angle))
                .matchedTransitionSource(id: Self.sourceID(for: word), in: liftNamespace)
                .position(shape.center)
                .transition(.opacity)
                .accessibilityLabel(Text(verbatim: word.text))
                .accessibilityHint("Shows where it came from")
            }
        }
        .frame(width: screenSize.width, height: screenSize.height, alignment: .topLeading)
        // Updates arrive about 15 times a second; ease between them.
        .animation(.linear(duration: 0.08), value: words)
    }

    /// The zoom source the sheet grows out of for this word.
    static func sourceID(for word: TrackedWord) -> String { "word-\(word.id)" }
}

/// The mark on a recognised word. It sits on real printed paper, so it always
/// uses the light-mode rubric values, whatever the app's theme.
struct WordHighlightStyle: ButtonStyle {
    private static let rubric = Color(red: 142 / 255, green: 42 / 255, blue: 34 / 255)
    private static let rubricSoft = Color(red: 239 / 255, green: 217 / 255, blue: 207 / 255)

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: 6)
        configuration.label
            .background(pressed ? Self.rubricSoft.opacity(0.6) : Self.rubric.opacity(0.08), in: shape)
            .overlay(shape.strokeBorder(pressed ? Self.rubric : Self.rubric.opacity(0.35),
                                        lineWidth: pressed ? 1.5 : 1))
            .contentShape(shape)
    }
}
