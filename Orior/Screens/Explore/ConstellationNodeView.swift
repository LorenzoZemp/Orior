import SwiftUI

/// A word in the constellation, drawn as a softly glowing card rather than an
/// outlined box, so words read as points of light.
struct ConstellationNodeView: View {
    let node: ConstellationLayout.Node
    /// Opened up to show the full meaning (tap to toggle).
    var isExpanded = false
    var onTap: () -> Void = {}
    /// Touch and hold: dive into this word's own constellation.
    var onHold: () -> Void = {}

    @State private var isPressing = false

    /// How wide a node grows when opened.
    static let expandedWidth: CGFloat = 280

    private var term: Term { node.term }
    private var isSide: Bool { node.kind == .satellite || node.kind == .part }

    var body: some View {
        Group {
            if isExpanded { openCard } else { restingCard }
        }
        .background(fill, in: .rect(cornerRadius: Radius.md))
        .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(edge, lineWidth: 1))
        .glow(glow)
        // A slight press-in while holding, so the dive feels deliberate.
        .scaleEffect(isPressing ? 0.95 : 1)
        .animation(.smooth(duration: 0.2), value: isPressing)
        .contentShape(.rect(cornerRadius: Radius.md))
        .onTapGesture(perform: onTap)
        .onLongPressGesture(minimumDuration: 0.45, perform: onHold) { isPressing = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(node.kind == .current ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, onTap)
        .accessibilityAction(named: "Explore its history", onHold)
    }

    /// The node at rest: form, language and one short line.
    private var restingCard: some View {
        VStack(spacing: 0) {
            Text(verbatim: term.form)
                .font(isSide ? .system(.body, design: .serif, weight: .semibold) : OriorTextStyle.nodeForm.font)
                // Old-language forms are italic; modern English stays upright.
                .italic(!term.isEnglish)
                .foregroundStyle(formColor)
                .minimumScaleFactor(0.75)
            if !isSide {
                // The label face without its uppercase: long names like
                // "Proto-Indo-European" must fit the node.
                Text(verbatim: term.languageName)
                    .font(OriorTextStyle.label.font)
                    .foregroundStyle(.inkMuted)
                    .minimumScaleFactor(0.75)
            }
            if let caption {
                Text(verbatim: caption)
                    .oriorText(.caption)
                    .foregroundStyle(.inkMuted)
                    // "via Vulgar Latin" may shrink to fit a satellite; spine
                    // glosses truncate so they all stay one size.
                    .minimumScaleFactor(isSide ? 0.8 : 1)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, isSide ? 6 : NodeWidth.spinePadding)
        .frame(width: node.frame.width, height: node.frame.height)
    }

    /// The node opened up: the whole meaning, and how to go deeper.
    private var openCard: some View {
        VStack(spacing: Space.s2) {
            Text(verbatim: term.form)
                .font(OriorTextStyle.nodeForm.font)
                .italic(!term.isEnglish)
                .foregroundStyle(formColor)
            Text(verbatim: term.languageName)
                .font(OriorTextStyle.label.font)
                .foregroundStyle(.inkMuted)
            if let meaning = term.meaning {
                Text(verbatim: meaning)
                    .oriorText(.body)
                    .foregroundStyle(.ink)
                    .lineLimit(6)
            }
            if let via = node.via {
                Text("via \(via)")
                    .oriorText(.caption)
                    .foregroundStyle(.inkMuted)
            }
            if node.kind != .current {
                Text("Touch and hold to explore")
                    .oriorText(.caption)
                    .foregroundStyle(.inkMuted)
                    .padding(.top, 2)
            }
        }
        .multilineTextAlignment(.center)
        .padding(Space.s4)
        .frame(width: Self.expandedWidth)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var caption: String? {
        Self.caption(for: term, kind: node.kind, via: node.via)
    }

    /// One short line under the form. Shared with `NodeWidth`, which measures it.
    static func caption(for term: Term, kind: ConstellationLayout.Kind, via: String?) -> String? {
        switch kind {
        case .current, .spine, .part:
            return term.meaning.map(OriginFormatter.sentenceCased)
        case .root:
            guard let meaning = term.meaning else { return String(localized: "the root") }
            return String(localized: "\(OriginFormatter.sentenceCased(meaning)) · the root")
        case .satellite:
            return via.map { String(localized: "via \($0)") }
        }
    }

    private var formColor: Color {
        switch node.kind {
        case .root: .gilt
        case .satellite: .verdigris
        default: .ink
        }
    }

    /// Resting nodes let the backdrop through a little; an open node is solid
    /// so nothing behind it shows through the text.
    private var fill: Color {
        Color.paperRaised.opacity(isExpanded ? 1 : isSide ? 0.7 : 0.85)
    }

    /// A 1pt edge at a fraction of the glow colour.
    private var edge: Color {
        switch node.kind {
        case .current: .rubric.opacity(0.3)
        case .root: .gilt.opacity(0.3)
        case .satellite: .verdigris.opacity(0.12)
        case .spine, .part: .hairline.opacity(0.5)
        }
    }

    private var glow: Glow {
        switch node.kind {
        case .current: .rubric
        case .root: .gilt
        case .satellite: .verdigris
        case .spine, .part: .ink
        }
    }

    private var accessibilityText: String {
        [term.languageName, term.form, caption].compactMap(\.self).joined(separator: ", ")
    }
}
