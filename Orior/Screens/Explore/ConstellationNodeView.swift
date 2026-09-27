import SwiftUI

/// A word in the constellation, drawn as a softly glowing card rather than an
/// outlined box, so words read as points of light.
struct ConstellationNodeView: View {
    let node: ConstellationLayout.Node

    private var term: Term { node.term }
    private var isSide: Bool { node.kind == .satellite || node.kind == .part }

    var body: some View {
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
        .background(fill, in: .rect(cornerRadius: Radius.md))
        .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(edge, lineWidth: 1))
        .glow(glow)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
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

    private var fill: Color {
        Color.paperRaised.opacity(isSide ? 0.7 : 0.85)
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
