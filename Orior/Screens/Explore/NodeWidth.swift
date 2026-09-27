import SwiftUI
import UIKit

/// Measures how wide a spine node needs to be for its form, language and
/// caption, so short words get narrow cards and long ones wide.
///
/// The layout places every node (and the lines between them) before any view
/// exists, so it needs the widths up front. It measures with UIFont versions of
/// the node's fonts, at the reader's Dynamic Type size.
struct NodeWidth {
    /// Horizontal padding inside a spine node, each side.
    static let spinePadding: CGFloat = 14

    private let form: UIFont
    private let italicForm: UIFont
    private let language: UIFont
    private let caption: UIFont

    init(dynamicTypeSize: DynamicTypeSize) {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize))
        func font(_ style: UIFont.TextStyle, weight: UIFont.Weight = .regular, serif: Bool = false,
                  italic: Bool = false) -> UIFont {
            var descriptor = UIFontDescriptor.preferredFontDescriptor(withTextStyle: style, compatibleWith: traits)
                .addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: weight]])
            if serif { descriptor = descriptor.withDesign(.serif) ?? descriptor }
            if italic { descriptor = descriptor.withSymbolicTraits(.traitItalic) ?? descriptor }
            return UIFont(descriptor: descriptor, size: 0)
        }
        // Mirrors OriorTextStyle: node-form (title 3, New York semibold),
        // label (footnote semibold) and caption.
        form = font(.title3, weight: .semibold, serif: true)
        italicForm = font(.title3, weight: .semibold, serif: true, italic: true)
        language = font(.footnote, weight: .semibold)
        caption = font(.caption1)
    }

    func spine(_ term: Term, _ kind: ConstellationLayout.Kind) -> CGFloat {
        func width(_ text: String?, _ font: UIFont) -> CGFloat {
            guard let text else { return 0 }
            return (text as NSString).size(withAttributes: [.font: font]).width
        }
        let content = max(
            width(term.form, term.isEnglish ? form : italicForm),
            width(term.languageName, language),
            width(ConstellationNodeView.caption(for: term, kind: kind, via: nil), caption)
        )
        return content.rounded(.up) + 2 * Self.spinePadding
    }
}
