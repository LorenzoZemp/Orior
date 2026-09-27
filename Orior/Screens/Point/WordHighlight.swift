import SwiftUI

/// Tappable marks over the content words Vision read, placed exactly over
/// each printed word on the aspect-filled preview.
struct WordHighlights: View {
    let frame: RecognizedFrame
    let liftNamespace: Namespace.ID
    /// The word tapped, and where it sits on screen (global coordinates).
    let onTap: (RecognizedWord, CGRect, String) -> Void

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            ForEach(Array(frame.words.enumerated()), id: \.offset) { index, word in
                let rect = PreviewMapping.viewRect(for: word.box, imageSize: frame.imageSize, in: proxy.size)
                    .insetBy(dx: -4, dy: -2)
                let sourceID = "\(word.text)#\(index)"
                Button {
                    onTap(word, rect.offsetBy(dx: origin.x, dy: origin.y), sourceID)
                } label: {
                    Color.clear.frame(width: rect.width, height: rect.height)
                }
                .buttonStyle(WordHighlightStyle())
                .matchedTransitionSource(id: sourceID, in: liftNamespace)
                .position(x: rect.midX, y: rect.midY)
                .accessibilityLabel(Text(verbatim: word.text))
                .accessibilityHint("Shows where it came from")
            }
        }
        .ignoresSafeArea()
        // Vision reports about seven times a second; ease between readings so
        // the marks glide with the page instead of jumping.
        .animation(.linear(duration: 0.14), value: frame.words)
    }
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
