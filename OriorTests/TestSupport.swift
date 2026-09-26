import Foundation
import SQLite3
import Testing
@testable import Orior

/// The small real-data extract built by the pipeline
/// (`uv run python -m orior_etym.build --reuse-graph --fixture`).
enum Fixture {
    static let store = try! EtymologyStore(url: url)

    /// The main English headword spelled `form`.
    static func word(_ form: String) throws -> Term {
        let term = try store.headwords(folded: form.etymologyFold).first { $0.form == form }
        return try #require(term, "\(form) is missing from the fixture")
    }

    fileprivate final class BundleToken {}
}


extension Fixture {
    static var url: URL {
        Bundle(for: BundleToken.self).url(forResource: "EtymologyFixture", withExtension: "sqlite")!
    }

    /// Every (form, fold) pair in the fixture, read straight from the file so the
    /// fold check doesn't need a test-only query on the store.
    static func formsAndFolds() throws -> [(form: String, fold: String)] {
        var db: OpaquePointer?
        try #require(sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        try #require(sqlite3_prepare_v2(db, "SELECT form, fold FROM terms", -1, &statement, nil) == SQLITE_OK)
        defer { sqlite3_finalize(statement) }
        var rows: [(String, String)] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            rows.append((String(cString: sqlite3_column_text(statement, 0)), String(cString: sqlite3_column_text(statement, 1))))
        }
        return rows
    }
}
