import SwiftData
import SwiftUI

/// The Liquid Glass sheet a word lifts into: its language and part of speech,
/// the word, a one-line definition and the way into its history.
struct WordSheet: View {
    let item: WordSheetItem

    @Environment(AppModel.self) private var model
    @Environment(\.etymologyStore) private var store
    @Environment(\.dismiss) private var dismiss
    /// Which sense (homonym) is showing. Seeded once from the item; the sheet
    /// owns it afterwards.
    @State private var selected: Int

    init(item: WordSheetItem) {
        self.item = item
        _selected = State(initialValue: item.selected)
    }

    private var term: Term? {
        item.senses.indices.contains(selected) ? item.senses[selected] : nil
    }

    /// Explore only makes sense when the word has at least one ancestor.
    private func hasLineage(_ term: Term) -> Bool {
        (try? store.hasAncestors(term.id)) ?? false
    }

    /// The height of the word block, for sheets that fit their content.
    @State private var fittedHeight: CGFloat = 320

    var body: some View {
        // With something to explore, the sheet sits at the medium detent with
        // the word centred above the Explore capsule. Without, it shrinks to fit.
        if item.senses.contains(where: hasLineage) {
            VStack(spacing: 0) {
                Spacer(minLength: Space.s6)
                wordBlock
                Spacer(minLength: Space.s6)
                Button("Explore") { if let term { model.explore(term) } }
                    .buttonStyle(CapsuleButtonStyle())
                    // Kept in place (hidden) for a sense without ancestors, so
                    // switching senses never moves the word.
                    .opacity(term.map(hasLineage) == true ? 1 : 0)
                    .disabled(term.map(hasLineage) != true)
            }
            .padding([.horizontal, .bottom], Space.s6)
            .overlay(alignment: .topLeading) { closeButton }
            .presentationDetents([.medium])
            .modifier(RecordsLookUp(term: term, selected: selected))
        } else {
            wordBlock
                .padding(.horizontal, Space.s6)
                .padding(.vertical, Space.s10)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fittedHeight = $0 }
                .frame(maxHeight: .infinity)
                .overlay(alignment: .topLeading) { closeButton }
                .presentationDetents([.height(fittedHeight)])
                .modifier(RecordsLookUp(term: term, selected: selected))
        }
    }

    /// A 44pt glass close button, top left.
    private var closeButton: some View {
        GlassCircleButton(title: "Close", systemImage: "xmark", role: .close) { dismiss() }
            .padding(Space.s4)
    }

    private var wordBlock: some View {
        VStack(spacing: Space.s4) {
            if let term {
                Text(verbatim: term.sheetLabel)
                    .oriorText(.label)
                    .foregroundStyle(.inkMuted)
            }
            if item.senses.count > 1 {
                HomonymPicker(count: item.senses.count, selected: $selected)
            }
            Text(verbatim: term?.form ?? item.written)
                .oriorText(.headword)
                .foregroundStyle(.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Rectangle()
                .fill(.hairline)
                .frame(width: 32, height: 1)
            // Every sense's meaning is laid out, only the selected one visible,
            // so the slot is as tall as the longest and nothing jumps on a switch.
            ZStack(alignment: .top) {
                if item.senses.isEmpty {
                    Meaning(term: nil, hasLineage: false)
                }
                ForEach(Array(item.senses.enumerated()), id: \.element.id) { index, sense in
                    Meaning(term: sense, hasLineage: hasLineage(sense))
                        .opacity(index == selected ? 1 : 0)
                        .accessibilityHidden(index != selected)
                }
            }
        }
        .multilineTextAlignment(.center)
    }
}

/// Saves each sense the reader views to Recent.
private struct RecordsLookUp: ViewModifier {
    let term: Term?
    let selected: Int
    @Environment(\.modelContext) private var modelContext

    func body(content: Content) -> some View {
        content.onChange(of: selected, initial: true) {
            if let term { RecentWord.record(term, in: modelContext) }
        }
    }
}

/// A sense's definition, and when there's no lineage to explore, a plain note
/// saying so. A word with no data at all reads just "Origin unknown".
private struct Meaning: View {
    let term: Term?
    let hasLineage: Bool

    var body: some View {
        VStack(spacing: Space.s4) {
            if let definition = term?.definition {
                Text(verbatim: definition)
                    .oriorText(.body)
                    .foregroundStyle(.inkMuted)
                    .lineLimit(3)
            }
            if !hasLineage {
                Text(term?.flags.contains(.uncertain) == true ? "Origin uncertain" : "Origin unknown")
                    .oriorText(term?.definition == nil ? .body : .caption)
                    .foregroundStyle(.inkMuted)
            }
        }
    }
}

/// Dictionary-style superscript numbers (¹ ² ³) for switching between words
/// spelled alike: bank the river edge, bank the institution, …
private struct HomonymPicker: View {
    let count: Int
    @Binding var selected: Int

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { index in
                Button {
                    selected = index
                } label: {
                    Text(verbatim: Self.superscript(index + 1))
                        .font(.system(.title, design: .serif, weight: .semibold))
                        .foregroundStyle(index == selected ? .ink : .inkMuted)
                        .frame(minWidth: 36, minHeight: 32)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Meaning \(index + 1) of \(count)")
                .accessibilityAddTraits(index == selected ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: selected)
    }

    private static func superscript(_ number: Int) -> String {
        let digits: [Character] = ["⁰", "¹", "²", "³", "⁴", "⁵", "⁶", "⁷", "⁸", "⁹"]
        return String(String(number).compactMap { $0.wholeNumberValue.map { digits[$0] } })
    }
}

private extension Term {
    /// "English · noun", shown uppercase in the `label` style.
    var sheetLabel: String {
        guard let partOfSpeech else { return languageName }
        return "\(languageName) · \(Self.partOfSpeechNames[partOfSpeech] ?? partOfSpeech)"
    }

    static let partOfSpeechNames = [
        "adj": String(localized: "adjective"),
        "adv": String(localized: "adverb"),
        "name": String(localized: "proper noun"),
        "prep": String(localized: "preposition"),
        "conj": String(localized: "conjunction"),
        "pron": String(localized: "pronoun"),
        "intj": String(localized: "interjection"),
        "det": String(localized: "determiner"),
        "num": String(localized: "numeral"),
        "prep_phrase": String(localized: "prepositional phrase"),
        "punct": String(localized: "punctuation"),
    ]
}
