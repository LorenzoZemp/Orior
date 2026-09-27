import CoreGraphics
import Foundation

/// One frame of the constellation: where each node and line is drawn right now,
/// part-way through a re-centre and with the gentle drift applied.
///
/// A single time value drives both, so the lines always meet their nodes; SwiftUI
/// animations can't move lines drawn in a `Canvas`. Pure, so it's unit-tested.
nonisolated struct ConstellationScene {
    struct PlacedNode: Identifiable {
        /// The term key; a node fading out during a dissolve gets a "was:" prefix
        /// so it can coexist with its replacement.
        let id: String
        let node: ConstellationLayout.Node
        let frame: CGRect
        let opacity: Double
    }

    struct PlacedEdge: Identifiable {
        let id: String
        let style: ConstellationLayout.Edge.Style
        let from: CGRect
        let to: CGRect
        let opacity: Double
    }

    let nodes: [PlacedNode]
    let edges: [PlacedEdge]

    /// - Parameters:
    ///   - progress: 0 at the start of a re-centre, 1 when settled. Ignored
    ///     without a previous layout.
    ///   - dissolve: cross-fade instead of gliding (Reduce Motion).
    ///   - drift: a small offset for each node key.
    init(from previous: ConstellationLayout?, to layout: ConstellationLayout, progress: Double,
         dissolve: Bool, drift: (String) -> CGSize = { _ in .zero }) {
        let t = previous == nil ? 1 : min(max(progress, 0), 1)
        let eased = 1 - pow(1 - t, 3)  // ease-out cubic: slow, weighty, no bounce

        func drifted(_ frame: CGRect, _ key: String) -> CGRect {
            let offset = drift(key)
            return frame.offsetBy(dx: offset.width, dy: offset.height)
        }

        var nodes: [PlacedNode] = []
        var edges: [PlacedEdge] = []
        let oldNodes = Dictionary((previous?.nodes ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        if dissolve, let previous {
            // The old constellation fades out where it was; the new fades in.
            var oldFrames: [String: CGRect] = [:]
            for node in previous.nodes {
                let frame = drifted(node.frame, node.id)
                oldFrames[node.id] = frame
                nodes.append(PlacedNode(id: "was:\(node.id)", node: node, frame: frame, opacity: 1 - eased))
            }
            for edge in previous.edges {
                if let from = oldFrames[edge.from], let to = oldFrames[edge.to] {
                    edges.append(PlacedEdge(id: "was:\(edge.id)", style: edge.style, from: from, to: to, opacity: 1 - eased))
                }
            }
            var newFrames: [String: CGRect] = [:]
            for node in layout.nodes {
                let frame = drifted(node.frame, node.id)
                newFrames[node.id] = frame
                nodes.append(PlacedNode(id: node.id, node: node, frame: frame, opacity: eased))
            }
            for edge in layout.edges {
                if let from = newFrames[edge.from], let to = newFrames[edge.to] {
                    edges.append(PlacedEdge(id: edge.id, style: edge.style, from: from, to: to, opacity: eased))
                }
            }
        } else {
            // Nodes in both glide to their new place; new ones fade in where they
            // land, and ones that are leaving fade out where they were.
            var frames: [String: CGRect] = [:]
            for node in layout.nodes {
                var frame = node.frame
                var opacity = 1.0
                if let old = oldNodes[node.id] {
                    frame = Self.interpolate(old.frame, node.frame, eased)
                } else if previous != nil {
                    opacity = eased
                }
                frame = drifted(frame, node.id)
                frames[node.id] = frame
                nodes.append(PlacedNode(id: node.id, node: node, frame: frame, opacity: opacity))
            }
            let newKeys = Set(layout.nodes.map(\.id))
            for node in previous?.nodes ?? [] where !newKeys.contains(node.id) {
                let frame = drifted(node.frame, node.id)
                frames[node.id] = frame
                nodes.append(PlacedNode(id: node.id, node: node, frame: frame, opacity: 1 - eased))
            }
            let newEdges = Set(layout.edges.map(\.id))
            let oldEdges = Set(previous?.edges.map(\.id) ?? [])
            for edge in layout.edges {
                if let from = frames[edge.from], let to = frames[edge.to] {
                    let opacity = previous == nil || oldEdges.contains(edge.id) ? 1 : eased
                    edges.append(PlacedEdge(id: edge.id, style: edge.style, from: from, to: to, opacity: opacity))
                }
            }
            for edge in previous?.edges ?? [] where !newEdges.contains(edge.id) {
                if let from = frames[edge.from], let to = frames[edge.to] {
                    edges.append(PlacedEdge(id: edge.id, style: edge.style, from: from, to: to, opacity: 1 - eased))
                }
            }
        }
        self.nodes = nodes
        self.edges = edges
    }

    private static func interpolate(_ a: CGRect, _ b: CGRect, _ t: Double) -> CGRect {
        CGRect(x: a.minX + (b.minX - a.minX) * t, y: a.minY + (b.minY - a.minY) * t,
               width: a.width + (b.width - a.width) * t, height: a.height + (b.height - a.height) * t)
    }
}

/// The slow, seeded float of each node. Every node gets its own phase and
/// period from its key, so the constellation breathes rather than marches.
nonisolated enum Drift {
    static func offset(for key: String, at time: TimeInterval, amplitude: CGFloat) -> CGSize {
        // FNV-1a: a stable hash (Swift's Hasher changes every launch).
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in key.utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x100000001b3
        }
        func unit(_ shift: UInt64) -> Double { Double((hash >> shift) & 0xFFFF) / 65535 }
        let periodX = 7 + 4 * unit(0), periodY = 8 + 4 * unit(16)
        let phaseX = 2 * .pi * unit(32), phaseY = 2 * .pi * unit(48)
        return CGSize(width: amplitude * sin(2 * .pi * time / periodX + phaseX),
                      height: amplitude * sin(2 * .pi * time / periodY + phaseY))
    }
}
