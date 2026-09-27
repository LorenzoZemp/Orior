import SwiftData
import SwiftUI

/// The reader's saved words, newest first. Each opens its constellation;
/// swipe left to unsave.
struct SavedView: View {
    @Environment(\.etymologyStore) private var store
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SavedWord.savedAt, order: .reverse) private var saved: [SavedWord]

    @State private var rows: [Row] = []
    @State private var exploring: Term?
    @Namespace private var exploreNamespace

    /// A saved word ready to show. `term` is nil if a newer database no longer
    /// has the key; the row still shows, reading "Origin unknown".
    struct Row: Identifiable {
        let key: String
        let form: String
        let term: Term?
        let origin: String
        var id: String { key }
    }

    var body: some View {
        List {
            ForEach(rows) { row in
                Button { exploring = row.term } label: {
                    WordRow(form: row.form, origin: row.origin) {
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.inkMuted)
                    }
                }
                .buttonStyle(.plain)
                .disabled(row.term == nil)
                .matchedTransitionSource(id: row.key, in: exploreNamespace)
                .swipeActions(edge: .trailing) {
                    Button("Unsave", systemImage: "bookmark.slash") { unsave(row.key) }
                        .tint(.verdigris)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: Space.s4 + 4, bottom: 0, trailing: Space.s4 + 4))
                .listRowSeparatorTint(.hairline)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .overlay {
            if rows.isEmpty {
                Text("Words you save appear here.")
                    .oriorText(.body)
                    .foregroundStyle(.inkMuted)
            }
        }
        .background { Backdrop() }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Saved")
                    .oriorText(.nodeForm)
                    .foregroundStyle(.ink)
            }
        }
        .onChange(of: saved.map(\.key), initial: true) {
            rows = SavedWord.unique(saved).map(row)
        }
        .fullScreenCover(item: $exploring) { term in
            ExploreView(word: term)
                .navigationTransition(.zoom(sourceID: term.key, in: exploreNamespace))
        }
    }

    private func row(_ word: SavedWord) -> Row {
        guard let term = try? store.term(key: word.key) else {
            return Row(key: word.key, form: word.form, term: nil, origin: OriginFormatter.text(for: .unknown))
        }
        let line = (try? store.originLine(for: term)) ?? .unknown
        return Row(key: word.key, form: term.form, term: term, origin: OriginFormatter.text(for: line))
    }

    private func unsave(_ key: String) {
        for copy in saved where copy.key == key {
            modelContext.delete(copy)
        }
    }
}
