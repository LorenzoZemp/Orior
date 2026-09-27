import CoreGraphics

/// Where every node of a constellation sits, before any drift.
///
/// The spine runs down the centre, word first and oldest root last. Related words
/// (satellites) hang beside the ancestor they descend from, alternating left and
/// right; the other parts of a built word ("un-" in "unhappy") sit beside the
/// word itself. Side nodes stack so they never overlap. A pure function of the
/// data and the width, so it's unit-tested.
nonisolated struct ConstellationLayout: Sendable {
    enum Kind: Sendable {
        case current, spine, root, satellite, part
    }

    struct Node: Identifiable, Sendable {
        let term: Term
        let kind: Kind
        let frame: CGRect
        /// The short name of the language a satellite's branch passed through,
        /// when it differs from its ancestor's ("Germanic"); satellites only.
        var via: String?

        var id: String { term.key }
    }

    struct Edge: Identifiable, Hashable, Sendable {
        enum Style: Sendable {
            /// Child to parent down the spine: a straight ink line.
            case spine
            /// Ancestor to satellite: a gentle verdigris curve.
            case branch
            /// The word to one of its parts: a gentle ink curve.
            case part
        }

        /// The spine node the line starts from, and the node it reaches.
        let from: String
        let to: String
        let style: Style

        var id: String { "\(from)>\(to)" }
    }

    static let spineSize = CGSize(width: 160, height: 80)
    /// Spine nodes size to their words between these widths; the side columns
    /// are placed for the widest, so they never move.
    static let spineWidths: ClosedRange<CGFloat> = 104...176
    static let sideSize = CGSize(width: 88, height: 56)
    /// `space-6` between spine nodes.
    static let spineGap: CGFloat = 24
    /// Room between stacked side nodes: the same `space-6` as the spine.
    static let stackGap: CGFloat = 24
    /// Left-hand side nodes sit a little above their anchor and right-hand ones a
    /// little below, so the branches curve rather than run flat.
    static let sideOffset: CGFloat = 36

    let nodes: [Node]
    let edges: [Edge]
    let size: CGSize

    /// - Parameter spineWidth: each spine node's natural width, measured from its
    ///   text by the view (`NodeWidth`); clamped to `spineWidths`.
    init(_ constellation: Constellation, width: CGFloat,
         spineWidth: (Term, Kind) -> CGFloat = { _, _ in ConstellationLayout.spineSize.width }) {
        var nodes: [Node] = []
        var edges: [Edge] = []
        var seen = Set<String>()

        // The spine, top to bottom.
        let lastIndex = constellation.spine.count - 1
        for (index, term) in constellation.spine.enumerated() {
            let kind: Kind = index == 0 ? .current : index == lastIndex ? .root : .spine
            let y = CGFloat(index) * (Self.spineSize.height + Self.spineGap)
            let nodeWidth = min(max(spineWidth(term, kind).rounded(.up), Self.spineWidths.lowerBound), Self.spineWidths.upperBound)
            let frame = CGRect(x: ((width - nodeWidth) / 2).rounded(), y: y, width: nodeWidth, height: Self.spineSize.height)
            nodes.append(Node(term: term, kind: kind, frame: frame))
            seen.insert(term.key)
            if index > 0 {
                edges.append(Edge(from: constellation.spine[index - 1].key, to: term.key, style: .spine))
            }
        }
        guard let word = constellation.spine.first else {
            self.nodes = []
            self.edges = []
            self.size = CGSize(width: width, height: 0)
            return
        }

        // Side nodes: the word's parts, then satellites by their ancestor.
        struct Pending {
            let term: Term
            let kind: Kind
            let anchor: Int
            var via: String?
        }
        var pending = constellation.parts.map { Pending(term: $0, kind: .part, anchor: 0) }
        let spineIndex = Dictionary(constellation.spine.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        pending += constellation.satellites.compactMap { satellite in
            spineIndex[satellite.ancestorID].map { anchor in
                // "via" only when the branch passed through another language:
                // "sauce via Vulgar Latin" off Latin sāl, but not "via Latin".
                let via = satellite.via.map(LanguageName.short)
                let anchorLanguage = LanguageName.short(constellation.spine[anchor].languageName)
                let shown = via == anchorLanguage || via == satellite.term.languageName ? nil : via
                return Pending(term: satellite.term, kind: .satellite, anchor: anchor, via: shown)
            }
        }
        pending.removeAll { !seen.insert($0.term.key).inserted }

        // Alternate sides per anchor, starting on the left; spread each group
        // around its anchor's centre.
        var groups: [Int: (left: [Pending], right: [Pending])] = [:]
        for item in pending {
            var group = groups[item.anchor] ?? ([], [])
            if group.left.count <= group.right.count { group.left.append(item) } else { group.right.append(item) }
            groups[item.anchor] = group
        }
        let pitch = Self.sideSize.height + Self.stackGap
        var left: [(item: Pending, y: CGFloat)] = []
        var right: [(item: Pending, y: CGFloat)] = []
        for (anchor, group) in groups {
            let anchorY = CGFloat(anchor) * (Self.spineSize.height + Self.spineGap) + Self.spineSize.height / 2
            for (side, offset) in [(group.left, -Self.sideOffset), (group.right, Self.sideOffset)] {
                let spread = CGFloat(side.count - 1) / 2
                let placed = side.enumerated().map { ($1, anchorY + offset + (CGFloat($0) - spread) * pitch) }
                if offset < 0 { left += placed } else { right += placed }
            }
        }

        // Side columns sit beside the widest possible spine node.
        let widestSpineX = ((width - Self.spineWidths.upperBound) / 2).rounded()
        let gap = max(8, min(Self.spineGap, widestSpineX - Self.sideSize.width - 8))
        let leftX = widestSpineX - gap - Self.sideSize.width
        let rightX = widestSpineX + Self.spineWidths.upperBound + gap
        for (column, x) in [(left, leftX), (right, rightX)] {
            // Top to bottom, pushing each node down just enough to clear the last.
            var nextMinY: CGFloat = 0
            let ordered = column.enumerated().sorted { ($0.element.y, $0.offset) < ($1.element.y, $1.offset) }
            for (_, entry) in ordered {
                let y = max(entry.y - Self.sideSize.height / 2, nextMinY)
                nextMinY = y + pitch
                nodes.append(Node(term: entry.item.term, kind: entry.item.kind,
                                  frame: CGRect(origin: CGPoint(x: x, y: y), size: Self.sideSize), via: entry.item.via))
                let anchorKey = entry.item.kind == .part ? word.key : constellation.spine[entry.item.anchor].key
                edges.append(Edge(from: anchorKey, to: entry.item.term.key, style: entry.item.kind == .part ? .part : .branch))
            }
        }

        self.nodes = nodes
        self.edges = edges
        self.size = CGSize(width: width, height: nodes.map(\.frame.maxY).max() ?? 0)
    }
}

/// Language names short enough for a satellite: "Proto-Germanic" → "Germanic",
/// "Ancient Greek" → "Greek", "Medieval Latin" → "Latin".
nonisolated enum LanguageName {
    static func short(_ name: String) -> String {
        var short = name
        for prefix in ["Proto-", "Ancient ", "Medieval "] where short.hasPrefix(prefix) {
            short.removeFirst(prefix.count)
        }
        return short == "Hellenic" ? "Greek" : short
    }
}
