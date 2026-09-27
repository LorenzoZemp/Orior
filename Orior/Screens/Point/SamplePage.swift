#if DEBUG
import SwiftUI

/// A printed page with highlighted words, standing in for the camera until
/// milestone 10. Tapping a highlight runs the real lift: the overlay rises and
/// the sheet zooms out of the word. Debug builds only.
struct SamplePage: View {
    let liftNamespace: Namespace.ID

    @Environment(AppModel.self) private var model
    @Environment(\.etymologyStore) private var store

    private static let text = """
        It is said that the soldiers of Rome were given a salary, and that the word \
        keeps a faint memory of salt. Language holds its history quietly, in plain sight.
        """
    /// Words the camera would skip (function words), left unhighlighted.
    private static let skipped: Set<String> = ["it", "is", "that", "the", "of", "were", "a", "and", "its", "in"]

    var body: some View {
        FlowLayout(lineHeight: 34) {
            ForEach(Array(Self.text.split(separator: " ").enumerated()), id: \.offset) { _, token in
                word(String(token))
            }
        }
        .font(.system(size: 19, design: .serif))
        .foregroundStyle(Color(red: 43 / 255, green: 35 / 255, blue: 29 / 255))
        .padding(.horizontal, 34)
        .padding(.vertical, 40)
        .frame(width: 342)
        .background(Color(red: 234 / 255, green: 226 / 255, blue: 208 / 255))
        .shadow(color: .black.opacity(0.35), radius: 35, y: 30)
        .rotationEffect(.degrees(-2))
        .environment(\.colorScheme, .light)
    }

    @ViewBuilder private func word(_ token: String) -> some View {
        let bare = token.trimmingCharacters(in: .punctuationCharacters)
        let trailing = String(token.dropFirst(bare.count))
        if Self.skipped.contains(bare.lowercased()) {
            Text(verbatim: token)
        } else {
            HStack(spacing: 0) {
                HighlightedWord(text: bare, liftNamespace: liftNamespace) { frame in
                    lift(bare, from: frame)
                }
                Text(verbatim: trailing)
            }
        }
    }

    private func lift(_ written: String, from frame: CGRect) {
        let senses = WordLookup(store: store).headwords(for: written)
        model.lift = LiftEvent(text: written, frame: frame)
        model.show(senses, written: written, sourceID: written)
    }
}

/// One highlighted word that reports where it sits on screen when tapped.
private struct HighlightedWord: View {
    let text: String
    let liftNamespace: Namespace.ID
    let onLift: (CGRect) -> Void

    @State private var frame: CGRect = .zero

    var body: some View {
        Button { onLift(frame) } label: { Text(verbatim: text) }
            .buttonStyle(WordHighlightStyle())
            .matchedTransitionSource(id: text, in: liftNamespace)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
    }
}

/// Lays words out left to right, wrapping onto new lines like printed text.
private struct FlowLayout: Layout {
    let lineHeight: CGFloat
    var spacing: CGFloat = 5

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 300
        let rows = arrange(subviews, width: width)
        return CGSize(width: width, height: CGFloat(rows.count) * lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (row, items) in arrange(subviews, width: bounds.width).enumerated() {
            var x = bounds.minX
            for index in items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + (CGFloat(row) + 0.5) * lineHeight),
                                      anchor: .leading, proposal: .unspecified)
                x += size.width + spacing
            }
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [[Int]] {
        var rows: [[Int]] = [[]]
        var x: CGFloat = 0
        for index in subviews.indices {
            let w = subviews[index].sizeThatFits(.unspecified).width
            if x + w > width, !rows[rows.count - 1].isEmpty {
                rows.append([])
                x = 0
            }
            rows[rows.count - 1].append(index)
            x += w + spacing
        }
        return rows
    }
}
#endif
