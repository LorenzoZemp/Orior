import SwiftUI

/// The glass capsule for typing a word. What you type is a word, so it's set
/// in New York; the icon and placeholder are muted.
struct SearchBar: View {
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    var onSubmit: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.inkMuted)
                .accessibilityHidden(true)
            TextField("Search any word", text: $text,
                      prompt: Text("Search any word").foregroundStyle(.inkMuted))
                .font(.system(.body, design: .serif))
                .foregroundStyle(.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused(focus)
                .onSubmit(onSubmit)
            if !text.isEmpty {
                Button("Clear text", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.inkMuted)
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .frame(height: ControlSize.searchBar)
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}
