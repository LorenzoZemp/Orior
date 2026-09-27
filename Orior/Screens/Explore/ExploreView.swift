import SwiftData
import SwiftUI

/// The constellation: a word's line of ancestors down the centre, with related
/// words drifting beside them. Opens full screen over the word sheet.
///
/// - Tap a node to open it up and read its meaning; tap anywhere to close it.
/// - Touch and hold a node to dive into its own constellation, a layer deeper.
/// - Drag anywhere to move the constellation about; it springs back when let go.
/// - Back (top left) leaves; once deeper, an X leaves and back moves top right
///   to climb one layer.
struct ExploreView: View {
    /// The word Explore opened on.
    let word: Term

    @Environment(AppModel.self) private var model
    @Environment(\.etymologyStore) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.modelContext) private var modelContext
    @Query private var saved: [SavedWord]

    /// Every word dived into, the current one last.
    @State private var history: [Term] = []
    @State private var constellation: Constellation?
    /// The constellation being left during a re-centre, and when it started.
    @State private var previous: Constellation?
    @State private var transitionStart: Date?
    /// The node opened up to show its meaning, by term key.
    @State private var expanded: String?
    /// Where the constellation rests (vertical scroll for tall spines) and how
    /// far the current drag has pulled it.
    @State private var rest: CGSize = .zero
    @State private var drag: CGSize = .zero
    @Namespace private var topBar

    /// How long a re-centre takes: slow and weighty.
    static let transitionDuration: TimeInterval = 0.7

    private var isDeeper: Bool { history.count > 1 }

    var body: some View {
        GeometryReader { proxy in
            if let constellation {
                let measure = NodeWidth(dynamicTypeSize: dynamicTypeSize)
                let layout = ConstellationLayout(constellation, width: proxy.size.width, spineWidth: measure.spine)
                let previousLayout = previous.map { ConstellationLayout($0, width: proxy.size.width, spineWidth: measure.spine) }
                let height = max(layout.size.height, previousLayout?.size.height ?? 0)
                ConstellationStage(
                    layout: layout,
                    previous: previousLayout,
                    transitionStart: transitionStart,
                    expanded: expanded,
                    onTap: toggle,
                    onHold: dive
                )
                .offset(x: rest.width + drag.width, y: Self.restingTop(content: height, viewport: proxy.size.height) + rest.height + drag.height)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
                .contentShape(.rect)
                .onTapGesture { collapse() }
                .gesture(pan(content: height, viewport: proxy.size.height))
            } else {
                Text("Origin unknown")
                    .oriorText(.body)
                    .foregroundStyle(.inkMuted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { topButtons }
        .background { Backdrop() }
        .sensoryFeedback(.impact(weight: .medium), trigger: history.count) { old, new in new > old }
        .onDisappear { model.isExploring = false }
        .onAppear {
            model.isExploring = true
            guard history.isEmpty else { return }
            history = [word]
            constellation = try? store.constellation(for: word)
        }
        .task(id: transitionStart) {
            // Drop the old layout once the re-centre has finished.
            guard transitionStart != nil else { return }
            try? await Task.sleep(for: .seconds(Self.transitionDuration))
            previous = nil
            transitionStart = nil
        }
    }

    // MARK: - Top bar

    /// Layer one: back top left, save top right. Deeper: X top left to leave,
    /// and back glides to the top right into one glass capsule with save.
    private var topButtons: some View {
        GlassEffectContainer(spacing: Space.s4) {
            HStack(spacing: 0) {
                if isDeeper {
                    GlassCircleButton(title: "Close", systemImage: "xmark", role: .close,
                                      glassID: "leading", glassNamespace: topBar) { dismiss() }
                } else {
                    backIcon
                        .glassEffect(.regular.interactive(), in: .circle)
                        .glassEffectID("leading", in: topBar)
                }
                Spacer()
                // One piece of glass: a circle around save alone, growing into a
                // capsule when back joins it.
                HStack(spacing: 0) {
                    if isDeeper { backIcon }
                    saveIcon
                }
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("trailing", in: topBar)
            }
        }
        .padding(.horizontal, Space.s4)
        .padding(.bottom, Space.s2)
    }

    private var backIcon: some View {
        topIcon("Back", systemImage: "chevron.left", action: back)
            .matchedGeometryEffect(id: "back", in: topBar)
    }

    /// Saves the word at the centre of the constellation.
    @ViewBuilder private var saveIcon: some View {
        if let current = history.last {
            let isSaved = saved.contains { $0.key == current.key }
            topIcon(isSaved ? "Unsave word" : "Save word", systemImage: isSaved ? "bookmark.fill" : "bookmark") {
                SavedWord.toggle(current, in: modelContext)
            }
            .sensoryFeedback(.selection, trigger: isSaved)
        }
    }

    /// A 44pt icon button; the glass around it comes from its group.
    private func topIcon(_ title: LocalizedStringKey, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .foregroundStyle(.ink)
                .frame(width: ControlSize.navButton, height: ControlSize.navButton)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
    }

    // MARK: - Moving about

    /// Short constellations sit centred; tall ones start at the top.
    private static func restingTop(content: CGFloat, viewport: CGFloat) -> CGFloat {
        max((viewport - content) / 2, Space.s6)
    }

    /// The lowest a tall constellation may be scrolled (0 when it fits).
    private static func lowestRest(content: CGFloat, viewport: CGFloat) -> CGFloat {
        min(0, viewport - content - 2 * Space.s6)
    }

    /// The constellation follows the finger in any direction. On release it
    /// springs back into place, keeping any vertical scroll within bounds (with
    /// a flick's momentum) so tall spines can still be read to the root.
    private func pan(content: CGFloat, viewport: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { drag = $0.translation }
            .onEnded { value in
                let flung = rest.height + value.predictedEndTranslation.height
                let settled = min(max(flung, Self.lowestRest(content: content, viewport: viewport)), 0)
                withAnimation(.smooth(duration: 0.55)) {
                    rest = CGSize(width: 0, height: settled)
                    drag = .zero
                }
            }
    }

    // MARK: - Nodes

    private func toggle(_ key: String) {
        withAnimation(.smooth(duration: 0.35)) {
            expanded = expanded == key ? nil : key
        }
    }

    private func collapse() {
        guard expanded != nil else { return }
        withAnimation(.smooth(duration: 0.35)) { expanded = nil }
    }

    /// Touch and hold: dive into this word's own constellation.
    private func dive(into term: Term) {
        guard term.id != history.last?.id else { return }
        withAnimation(.smooth) { history.append(term) }
        show(term)
    }

    /// Back climbs a layer; on the first layer it leaves Explore.
    private func back() {
        guard isDeeper else {
            dismiss()
            return
        }
        withAnimation(.smooth) { _ = history.removeLast() }
        show(history[history.count - 1])
    }

    private func show(_ term: Term) {
        guard let next = try? store.constellation(for: term) else { return }
        previous = constellation
        constellation = next
        transitionStart = .now
        withAnimation(.smooth(duration: 0.5)) {
            expanded = nil
            rest = .zero
        }
    }
}

/// Draws the constellation, frame by frame while it drifts or re-centres, and
/// stays still otherwise.
private struct ConstellationStage: View {
    let layout: ConstellationLayout
    let previous: ConstellationLayout?
    let transitionStart: Date?
    let expanded: String?
    let onTap: (String) -> Void
    let onHold: (Term) -> Void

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
                // Lines and the other nodes dim while one node is open.
                .opacity(expanded == nil ? 1 : 0.3)
                .accessibilityHidden(true)
                ForEach(scene.nodes) { placed in
                    let isOpen = placed.id == expanded
                    // A slot the size of the resting node; an open node grows out
                    // of it towards the middle of the screen.
                    Color.clear
                        .frame(width: placed.frame.width, height: placed.frame.height)
                        .overlay(alignment: Self.growth(for: placed, in: layout.size.width)) {
                            ConstellationNodeView(
                                node: placed.node,
                                isExpanded: isOpen,
                                onTap: { onTap(placed.node.id) },
                                onHold: { onHold(placed.node.term) }
                            )
                        }
                        .position(x: placed.frame.midX, y: placed.frame.midY)
                        .opacity(placed.opacity * (expanded == nil || isOpen ? 1 : 0.3))
                        .zIndex(isOpen ? 1 : 0)
                        .allowsHitTesting(placed.opacity > 0.5)
                        .accessibilityHidden(placed.opacity < 0.5)
                }
            }
            .frame(width: layout.size.width, height: height, alignment: .topLeading)
        }
    }

    /// Side nodes grow inwards from their outer edge; spine nodes grow evenly.
    private static func growth(for placed: ConstellationScene.PlacedNode, in width: CGFloat) -> Alignment {
        if placed.frame.maxX < width / 2 { return .topLeading }
        if placed.frame.minX > width / 2 { return .topTrailing }
        return .top
    }

    private func scene(at date: Date) -> ConstellationScene {
        let progress = transitionStart.map { date.timeIntervalSince($0) / ExploreView.transitionDuration } ?? 1
        let time = date.timeIntervalSinceReferenceDate
        let drifting = drifting
        let expanded = expanded
        return ConstellationScene(from: transitionStart == nil ? nil : previous, to: layout,
                                  progress: progress, dissolve: reduceMotion) { key in
            // Spine nodes barely move; satellites float a little more. An open
            // node holds still so it's easy to read.
            guard drifting, key != expanded else { return .zero }
            return Drift.offset(for: key, at: time, amplitude: layout.nodes.first { $0.id == key }?.kind == .satellite ? 4 : 2)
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
