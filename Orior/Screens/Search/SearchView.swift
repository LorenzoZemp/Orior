import SwiftData
import SwiftUI

/// Type a word to find it; with nothing typed, the words looked up recently.
struct SearchView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.etymologyStore) private var store
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \RecentWord.lookedUpAt, order: .reverse) private var recents: [RecentWord]
    @Query private var saved: [SavedWord]

    @State private var query = ""
    @State private var results: [Row] = []
    @State private var recentRows: [Row] = []
    @FocusState private var searchFocused: Bool

    /// A word ready to show: the term and its one-line origin.
    struct Row: Identifiable {
        let term: Term
        let origin: String
        var id: String { term.key }
    }

    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        VStack(spacing: Space.s6) {
            SearchBar(text: $query, focus: $searchFocused, onSubmit: openFirstResult)
                .padding(.horizontal, Space.s4)
            List {
                if isSearching {
                    rows(results)
                } else if !recentRows.isEmpty {
                    Section {
                        rows(recentRows)
                    } header: {
                        recentHeader
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .overlay {
                if isSearching, results.isEmpty {
                    Text("No words found")
                        .oriorText(.body)
                        .foregroundStyle(.inkMuted)
                }
            }
        }
        .background { Backdrop() }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Saved words", systemImage: "bookmark") { model.path.append(.saved) }
            }
        }
        .task {
            // Raise the keyboard once the push has finished: animating both at
            // once made the slide stutter.
            try? await Task.sleep(for: .seconds(0.45))
            searchFocused = true
        }
        .onChange(of: query) { results = search(query) }
        .onChange(of: recents.map(\.key), initial: true) { _, keys in
            recentRows = keys.compactMap { key in (try? store.term(key: key)).flatMap(row) }
        }
    }

    private func rows(_ rows: [Row]) -> some View {
        let savedKeys = Set(saved.map(\.key))
        return ForEach(rows) { row in
            let isSaved = savedKeys.contains(row.term.key)
            Button { open(row.term) } label: {
                WordRow(form: row.term.form, origin: row.origin) {
                    if isSaved {
                        Image(systemName: "bookmark.fill")
                            .font(.footnote)
                            .foregroundStyle(.inkMuted)
                            .accessibilityLabel("Saved")
                    }
                }
            }
            .buttonStyle(.plain)
            // Left swipe only, and never red: on iOS a red swipe means Delete.
            .swipeActions(edge: .trailing) {
                Button(isSaved ? "Unsave" : "Save", systemImage: isSaved ? "bookmark.slash" : "bookmark.fill") {
                    SavedWord.toggle(row.term, in: modelContext)
                }
                .tint(.verdigris)
            }
            .listRowBackground(Color.clear)
            // The row pads itself vertically; List's own insets would double it.
            .listRowInsets(EdgeInsets(top: 0, leading: Space.s4 + 4, bottom: 0, trailing: Space.s4 + 4))
            .listRowSeparatorTint(.hairline)
        }
    }

    /// "Recent" with a quiet Clear, in the uppercase `label` style.
    private var recentHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Recent")
                .oriorText(.label)
            Spacer()
            Button("Clear") {
                withAnimation(.smooth) { RecentWord.clearAll(in: modelContext) }
            }
            .font(.footnote)
            .buttonStyle(.plain)
        }
        .foregroundStyle(.inkMuted)
        .listRowInsets(.horizontal, Space.s4 + 4)
    }

    private func search(_ text: String) -> [Row] {
        let terms = (try? store.search(prefix: text)) ?? []
        return terms.compactMap(row)
    }

    private func row(_ term: Term) -> Row? {
        let line = (try? store.originLine(for: term)) ?? .unknown
        return Row(term: term, origin: OriginFormatter.text(for: line))
    }

    /// Opens the sheet on every sense of this spelling, starting at this one.
    private func open(_ term: Term) {
        let senses = (try? store.homonyms(of: term)) ?? [term]
        model.show(senses, written: term.form, selected: senses.firstIndex(of: term) ?? 0)
    }

    private func openFirstResult() {
        if let first = results.first { open(first.term) }
    }
}
