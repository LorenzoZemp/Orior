import CoreGraphics
import Testing
@testable import Orior

/// Explore's layout: the spine reads top to bottom, side nodes sit beside the
/// node they belong to, and nothing overlaps or leaves the screen.
struct ConstellationLayoutTests {
    private let width: CGFloat = 402  // iPhone 17 Pro

    private func layout(_ form: String) throws -> ConstellationLayout {
        ConstellationLayout(try Fixture.store.constellation(for: Fixture.word(form)), width: width)
    }

    @Test func spineRunsDownTheCentreFromWordToRoot() throws {
        let layout = try layout("salary")
        let spine = layout.nodes.filter { [.current, .spine, .root].contains($0.kind) }

        #expect(spine.first?.kind == .current && spine.first?.term.form == "salary")
        #expect(spine.last?.kind == .root)
        #expect(zip(spine, spine.dropFirst()).allSatisfy { $0.frame.maxY < $1.frame.minY })
        #expect(spine.allSatisfy { abs($0.frame.midX - width / 2) < 1 })
    }

    @Test(arguments: ["salary", "window", "unhappy", "mother", "disaster"])
    func nodesNeverOverlapOrLeaveTheScreen(word: String) throws {
        let frames = try layout(word).nodes.map(\.frame)
        for (index, frame) in frames.enumerated() {
            #expect(frame.minX >= 0 && frame.maxX <= width && frame.minY >= 0)
            for other in frames[(index + 1)...] {
                #expect(!frame.intersects(other))
            }
        }
    }

    @Test func satellitesHangBesideTheirAncestor() throws {
        let constellation = try Fixture.store.constellation(for: Fixture.word("salary"))
        let layout = ConstellationLayout(constellation, width: width)
        let spineKeys = Set(constellation.spine.map(\.key))
        let satellites = layout.nodes.filter { $0.kind == .satellite }

        #expect(satellites.count == constellation.satellites.count)
        for satellite in satellites {
            // One branch per satellite, drawn from a spine node.
            let branches = layout.edges.filter { $0.to == satellite.id }
            #expect(branches.count == 1 && branches.allSatisfy { $0.style == .branch && spineKeys.contains($0.from) })
        }
        // "via" appears only when the branch left the ancestor's language.
        let sal = try #require(constellation.spine.first { $0.form == "sāl" })
        let fromSal = satellites.filter { node in layout.edges.contains { $0.to == node.id && $0.from == sal.key } }
        #expect(fromSal.allSatisfy { $0.via != "Latin" })
        #expect(fromSal.contains { $0.via == "Vulgar Latin" })
        // Both sides are used.
        #expect(satellites.contains { $0.frame.maxX < width / 2 } && satellites.contains { $0.frame.minX > width / 2 })
    }

    /// "unhappy" follows "happy" down the spine; "un-" sits beside the word.
    @Test func partsSitBesideTheWord() throws {
        let layout = try layout("unhappy")
        let word = try #require(layout.nodes.first { $0.kind == .current })
        let parts = layout.nodes.filter { $0.kind == .part }

        #expect(!parts.isEmpty)
        for part in parts {
            #expect(layout.edges.contains { $0.from == word.id && $0.to == part.id && $0.style == .part })
        }
    }
}

/// One frame of a re-centre: nodes glide from where they were, newcomers fade in.
struct ConstellationSceneTests {
    @Test func reCentringGlidesSharedNodesAndFadesTheRest() throws {
        let store = Fixture.store
        let salary = try store.constellation(for: Fixture.word("salary"))
        let root = try #require(salary.root)
        let before = ConstellationLayout(salary, width: 402)
        let after = ConstellationLayout(try store.constellation(for: root), width: 402)

        let start = ConstellationScene(from: before, to: after, progress: 0, dissolve: false)
        let end = ConstellationScene(from: before, to: after, progress: 1, dissolve: false)

        // The root starts where it was and ends where it now belongs.
        let rootKey = root.key
        #expect(start.nodes.first { $0.id == rootKey }?.frame == before.nodes.first { $0.id == rootKey }?.frame)
        #expect(end.nodes.first { $0.id == rootKey }?.frame == after.nodes.first { $0.id == rootKey }?.frame)
        // The old word fades out; by the end only the new constellation is visible.
        #expect(start.nodes.first { $0.id == salary.word.key }?.opacity == 1)
        let visible = Set(end.nodes.filter { $0.opacity > 0 }.map(\.id))
        #expect(visible == Set(after.nodes.map(\.id)))
    }

    @Test func dissolveNeverMovesANode() throws {
        let store = Fixture.store
        let salary = try store.constellation(for: Fixture.word("salary"))
        let before = ConstellationLayout(salary, width: 402)
        let after = ConstellationLayout(try store.constellation(for: #require(salary.root)), width: 402)
        let frames = (before.nodes + after.nodes).map(\.frame)

        let middle = ConstellationScene(from: before, to: after, progress: 0.5, dissolve: true)
        #expect(middle.nodes.allSatisfy { frames.contains($0.frame) })
    }
}

/// Spine cards fit their words, within limits, and stay centred.
struct ConstellationWidthTests {
    @Test func spineNodesTakeTheirMeasuredWidthWithinLimits() throws {
        let constellation = try Fixture.store.constellation(for: Fixture.word("salary"))
        let widths: [String: CGFloat] = [constellation.spine[0].key: 400, constellation.spine[1].key: 20]
        let layout = ConstellationLayout(constellation, width: 402) { term, _ in widths[term.key] ?? 130 }
        let spine = layout.nodes.filter { $0.kind != .satellite && $0.kind != .part }

        #expect(spine[0].frame.width == ConstellationLayout.spineWidths.upperBound)
        #expect(spine[1].frame.width == ConstellationLayout.spineWidths.lowerBound)
        #expect(spine[2].frame.width == 130)
        #expect(spine.allSatisfy { abs($0.frame.midX - 201) <= 0.5 })
    }
}
