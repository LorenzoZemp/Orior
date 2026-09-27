import SwiftUI

/// A word in a list (Recent, search results, later Saved): the word in New York
/// over a one-line taste of its origin.
struct WordRow<Accessory: View>: View {
    let form: String
    let origin: String
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: form)
                    .oriorText(.nodeForm)
                    .foregroundStyle(.ink)
                Text(verbatim: origin)
                    .font(.footnote)
                    .foregroundStyle(.inkMuted)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            accessory
        }
        .padding(.vertical, 12)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

extension WordRow where Accessory == EmptyView {
    init(form: String, origin: String) {
        self.init(form: form, origin: origin) { EmptyView() }
    }
}

/// The full-width capsule for a screen's main action (Explore): `rubric` with
/// paper-coloured text, dimming slightly while pressed.
struct CapsuleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.paper)
            .frame(maxWidth: .infinity, minHeight: ControlSize.searchBar)
            .background(.rubric, in: .capsule)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(.capsule)
    }
}
