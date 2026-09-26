import Foundation
import Testing
@testable import Orior

/// Milestone 5's budget: every query the UI runs on the full bundled database
/// stays under 20 ms (today they take well under 1 ms, so this has headroom).
/// Serialized because every case measures the one shared store: run in parallel,
/// they'd time each other's queries waiting in its queue.
@Suite(.serialized)
struct EtymologyPerformanceTests {
    let store = EtymologyStore.bundled
    let budget = Duration.milliseconds(20)

    /// Slowest of a few runs, after one warm-up to load pages from disk.
    func slowest(_ work: () throws -> Void) rethrows -> Duration {
        try work()
        let clock = ContinuousClock()
        var worst = Duration.zero
        for _ in 0..<5 { worst = max(worst, try clock.measure(work)) }
        return worst
    }

    @Test(arguments: ["salary", "the", "water", "star", "mother", "set"])
    func constellationFitsTheBudget(word: String) throws {
        let term = try #require(try store.headwords(folded: word).first)
        let time = try slowest { _ = try store.constellation(for: term) }
        #expect(time < budget, "\(word): \(time)")
    }

    @Test(arguments: ["s", "a", "sal", "un", "the"])
    func searchFitsTheBudget(prefix: String) throws {
        let time = try slowest { _ = try store.search(prefix: prefix) }
        #expect(time < budget, "\(prefix): \(time)")
    }

    @Test func lookupAndOriginFitTheBudget() throws {
        let lookup = WordLookup(store: store)
        let time = try slowest {
            for word in ["Salaries", "geese", "Bank", "unhappy"] {
                if let term = lookup.headwords(for: word).first { _ = try store.originLine(for: term) }
            }
        }
        #expect(time < budget * 4, "\(time)")
    }
}
