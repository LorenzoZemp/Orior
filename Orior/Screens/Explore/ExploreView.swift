import SwiftUI

/// The constellation: a word's line of ancestors down the centre, with related
/// words drifting beside them. Tapping a node re-centres on it; back walks
/// those steps before leaving.
struct ExploreView: View {
    let key: String

    @Environment(\.etymologyStore) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Every word re-centred on, the current one last.
    @State private var history: [Term] = []
    @State private var constellation: Constellation?
    /// The constellation being left during a re-centre, and when it started.
    @State private var previous: Constellation?
    @State private var transitionStart: Date?
    @State private var scrollPosition = ScrollPosition(edge: .top)

    /// How long a re-centre takes: slow and weighty.
    static let transitionDuration: TimeInterval = 0.7

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                if let constellation {
                    let measure = NodeWidth(dynamicTypeSize: dynamicTypeSize)
                    let layout = ConstellationLayout(constellation, width: proxy.size.width, spineWidth: measure.spine)
                    ConstellationStage(
                        layout: layout,
                        previous: previous.map { ConstellationLayout($0, width: proxy.size.width, spineWidth: measure.spine) },
                        transitionStart: transitionStart,
                        onSelect: recentre
                    )
                    .padding(.vertical, Space.s6)
                    .frame(minHeight: proxy.size.height)
                } else {
                    Text("Origin unknown")
                        .oriorText(.body)
                        .foregroundStyle(.inkMuted)
                        .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                }
            }
            .scrollPosition($scrollPosition)
        }
        .background { Backdrop() }
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Back", systemImage: "chevron.left", action: back)
            }
        }
        .onAppear {
            guard history.isEmpty, let term = try? store.term(key: key) else { return }
            history = [term]
            constellation = try? store.constellation(for: term)
        }
        .task(id: transitionStart) {
            // Drop the old layout once the re-centre has finished.
            guard transitionStart != nil else { return }
            try? await Task.sleep(for: .seconds(Self.transitionDuration))
            previous = nil
            transitionStart = nil
        }
    }

    private func recentre(on term: Term) {
        guard term.id != history.last?.id else { return }
        history.append(term)
        show(term)
    }

    /// Back steps through re-centred words first, then leaves Explore.
    private func back() {
        guard history.count > 1 else {
            dismiss()
            return
        }
        history.removeLast()
        show(history[history.count - 1])
    }

    private func show(_ term: Term) {
        guard let next = try? store.constellation(for: term) else { return }
        previous = constellation
        constellation = next
        transitionStart = .now
        withAnimation(.smooth) { scrollPosition.scrollTo(edge: .top) }
    }
}

/// Draws the constellation, frame by frame while it drifts or re-centres, and
/// stays still otherwise.
private struct ConstellationStage: View {
    let layout: ConstellationLayout
    let previous: ConstellationLayout?
    let transitionStart: Date?
    let onSelect: (Term) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(SettingsKey.floatingConstellation) private var floating = true

    private var drifting: Bool { floating && !reduceMotion }

    var body: some View {
        let height = max(layout.size.height, previous?.size.height ?? 0)
        TimelineView(.animation(paused: !drifting && transitionStart == nil)) { context in
            let scene = scene(at: context.date)
            ZStack(alignment: .topLeading) {
                Canvas { canvas, _ in
                    for edge in scene.edges {
                        canvas.stroke(Self.path(for: edge), with: .color(Self.color(for: edge.style).opacity(edge.opacity)),
                                      lineWidth: 1)
                    }
                }
                .accessibilityHidden(true)
                ForEach(scene.nodes) { placed in
                    Button { onSelect(placed.node.term) } label: {
                        ConstellationNodeView(node: placed.node)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(placed.node.kind == .current ? .isSelected : [])
                    .accessibilityHint(placed.node.kind == .current ? "" : String(localized: "Shows this word's history"))
                    .position(x: placed.frame.midX, y: placed.frame.midY)
                    .opacity(placed.opacity)
                    .allowsHitTesting(placed.opacity > 0.5)
                    .accessibilityHidden(placed.opacity < 0.5)
                }
            }
            .frame(width: layout.size.width, height: height, alignment: .topLeading)
        }
    }

    private func scene(at date: Date) -> ConstellationScene {
        let progress = transitionStart.map { date.timeIntervalSince($0) / ExploreView.transitionDuration } ?? 1
        let time = date.timeIntervalSinceReferenceDate
        let drifting = drifting
        return ConstellationScene(from: transitionStart == nil ? nil : previous, to: layout,
                                  progress: progress, dissolve: reduceMotion) { key in
            // Spine nodes barely move; satellites float a little more.
            drifting ? Drift.offset(for: key, at: time, amplitude: layout.nodes.first { $0.id == key }?.kind == .satellite ? 4 : 2) : .zero
        }
    }

    private static func color(for style: ConstellationLayout.Edge.Style) -> Color {
        switch style {
        case .spine, .part: Color.ink.opacity(0.28)
        case .branch: Color.verdigris.opacity(0.45)
        }
    }

    /// Spine lines run straight from one node's foot to the next one's head;
    /// branches leave the side of their ancestor in a gentle S-curve.
    private static func path(for edge: ConstellationScene.PlacedEdge) -> Path {
        Path { path in
            let from = edge.from, to = edge.to
            if edge.style == .spine {
                path.move(to: CGPoint(x: from.midX, y: from.maxY))
                path.addLine(to: CGPoint(x: to.midX, y: to.minY))
            } else {
                let leftward = to.midX < from.midX
                let start = CGPoint(x: leftward ? from.minX : from.maxX, y: from.midY)
                let end = CGPoint(x: leftward ? to.maxX : to.minX, y: to.midY)
                let bend: CGFloat = leftward ? -10 : 10
                path.move(to: start)
                path.addCurve(to: end, control1: CGPoint(x: start.x + bend, y: start.y),
                              control2: CGPoint(x: end.x - bend, y: end.y))
            }
        }
    }
}
