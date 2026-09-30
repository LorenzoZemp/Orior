import SwiftUI

/// Credits for the data and code Orior is built on. Wiktionary's CC BY-SA
/// licence requires the attribution, and GRDB's MIT licence requires its notice.
/// Long reading, so it sits on opaque paper rather than the camera backdrop.
struct SourcesView: View {
    @Environment(\.etymologyStore) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s6) {
                section("Etymologies and definitions") {
                    Text("Word histories and definitions come from [Wiktionary](https://en.wiktionary.org), written by its contributors, and were extracted with wiktextract via [Kaikki.org](https://kaikki.org).")
                    Text("Orior's word database is adapted from Wiktionary and shared under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).")
                    if let date = store.sourceDate() {
                        Text("Wiktionary dump of \(date, format: .dateTime.day().month(.wide).year())")
                            .foregroundStyle(.inkMuted)
                    }
                }
                rule
                section("Word frequencies") {
                    Text("Word frequencies come from [wordfreq](https://github.com/rspeer/wordfreq) by Robyn Speer, whose data is shared under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).")
                    // wordfreq's licence passes on these credits: SUBTLEX must be
                    // credited and described as freely available.
                    Text("wordfreq draws on the freely available [SUBTLEX](http://crr.ugent.be/programs-data/subtitle-frequencies) lists by Marc Brysbaert et al., [OpenSubtitles](https://www.opensubtitles.org), [Google Books Ngrams](https://books.google.com/ngrams), Wikipedia, ParaCrawl and the Leeds Internet Corpus.")
                }
                rule
                section("Software") {
                    Text("Orior reads its word database with [GRDB.swift](https://github.com/groue/GRDB.swift).")
                    // Licence text is quoted, never translated, so it stays out of
                    // the String Catalog.
                    Text(verbatim: Self.grdbLicence)
                        .oriorText(.caption)
                        .foregroundStyle(.inkMuted)
                }
            }
            .padding(Space.s4)
        }
        .tint(.verdigris)  // Links inside Text aren't underlined; colour marks them.
        .background(Color.paper.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Sources and credits")
                    .oriorText(.nodeForm)
                    .foregroundStyle(.ink)
            }
        }
    }

    private func section(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text(title)
                .oriorText(.label)
                .foregroundStyle(.inkMuted)
            VStack(alignment: .leading, spacing: Space.s2) {
                content()
            }
            .oriorText(.body)
            .foregroundStyle(.ink)
        }
    }

    private var rule: some View {
        Rectangle()
            .fill(.hairline)
            .frame(height: 1)
    }

    /// Verbatim from GRDB.swift 7.x's LICENSE.
    private static let grdbLicence = """
        Copyright (C) 2015-2025 Gwendal Roué

        Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

        The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
        """
}
