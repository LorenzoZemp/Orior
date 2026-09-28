import SwiftUI

/// The launch screen: the live camera, with search and settings in the corners.
///
/// Orior locks on to the content words on the page (`WordReader`) and marks
/// each with a highlight; tapping one lifts it into the word sheet. A single
/// word held steady for half a second lifts itself. Reading pauses while the
/// sheet is up.
///
/// The camera runs only while Point is on screen (nothing pushed, Explore not
/// open, app active). Whenever it stops, its last frame becomes the frozen,
/// blurred backdrop behind the other screens. In Simulator, which has no camera,
/// debug builds show a still of a printed page read by the same pipeline.
struct PointView: View {
    let liftNamespace: Namespace.ID

    @Environment(AppModel.self) private var model
    @Environment(\.etymologyStore) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @AppStorage(SettingsKey.liftAutomatically) private var liftAutomatically = true
    @AppStorage(SettingsKey.haptics) private var haptics = true
    @State private var access = CameraAccess.current
    @State private var camera = CameraSession()
    @State private var mapper = PreviewMapper()
    /// The latest locked-on words.
    @State private var snapshot: ReaderSnapshot?
    @State private var screenSize: CGSize = .zero
    /// Counts lifts, to play the haptic.
    @State private var lifts = 0
    #if DEBUG
    @State private var still: CGImage?
    #endif

    private var reader: WordReader { camera.reader }
    private var isOnScreen: Bool { model.path.isEmpty && !model.isExploring && scenePhase == .active }
    private var cameraShouldRun: Bool { access == .granted && isOnScreen }
    /// Reading runs while the page is visible and the sheet is closed.
    private var isReading: Bool {
        (access == .granted || access == .unavailable) && isOnScreen && model.sheet == nil
    }
    private var hasWords: Bool { !(snapshot?.words.isEmpty ?? true) }

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            switch access {
            case .granted:
                CameraPreview(session: camera.captureSession, mapper: mapper)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            case .denied:
                deniedPrompt
            case .undetermined:
                EmptyView()
            case .unavailable:
                #if DEBUG
                if let still {
                    Image(decorative: still, scale: StillFrame.scale)
                        .resizable()
                        .scaledToFill()
                        .ignoresSafeArea()
                }
                #endif
            }
            if let snapshot {
                WordHighlights(words: snapshot.words, screenSize: screenSize, shape: screenShape,
                               liftNamespace: liftNamespace, onTap: lift)
                    .ignoresSafeArea()
                    // Kept (hidden) under the sheet so it can zoom back into its word.
                    .opacity(model.sheet == nil ? 1 : 0)
            }
        }
        // The highlights map onto the whole screen, like the preview.
        .background {
            Color.clear
                .ignoresSafeArea()
                .onGeometryChange(for: CGSize.self) { $0.size } action: { screenSize = $0 }
        }
        .overlay(alignment: .bottom) { cornerButtons }
        .overlay(alignment: .top) { hint }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .sensoryFeedback(trigger: lifts) { _, _ in haptics ? .impact(weight: .light) : nil }
        .task {
            if access == .undetermined { access = await CameraAccess.request() }
            #if DEBUG
            if access == .unavailable, still == nil, let page = StillFrame.page() {
                still = page
                model.frozenFrame = FrozenFrame.make(from: page)
            }
            #endif
        }
        .task {
            // A fresh stream each time Point appears: covering Point cancels
            // this task, which ends the stream it was reading.
            for await update in reader.updates() {
                snapshot = update
                if let word = update.lift, model.sheet == nil { lift(word) }
            }
        }
        .task(id: cameraShouldRun) {
            if cameraShouldRun {
                await camera.start()
            } else {
                // Freeze the view the reader just had, then save the battery.
                if let frame = camera.latestFrame { model.frozenFrame = frame }
                await camera.stop()
            }
        }
        #if DEBUG
        .task(id: isReading && access == .unavailable) { await readStillPage() }
        #endif
        .onChange(of: isReading, initial: true) { reader.setActive(isReading) }
        .onChange(of: liftAutomatically, initial: true) { reader.setAutoLift(liftAutomatically) }
        .onChange(of: scenePhase) {
            // They may have changed camera access in Settings.
            if scenePhase == .active { access = CameraAccess.current }
        }
    }

    /// Opens a word in the sheet, which zooms out of its highlight.
    private func lift(_ word: TrackedWord) {
        // Don't lift it again by itself once the sheet closes.
        reader.suppress(word.fold)
        let senses = WordLookup(store: store).headwords(for: word.text)
        model.show(senses, written: word.text, sourceID: WordHighlights.sourceID(for: word))
        lifts += 1
    }

    /// Where a word sits on screen: each corner as the camera preview draws
    /// it, or on the aspect-filled still page in Simulator.
    private func screenShape(for word: TrackedWord) -> ScreenWord {
        let imageSize = snapshot?.imageSize ?? .zero
        let corners = word.quad.corners.map { point -> CGPoint in
            if access == .granted, let mapped = mapper.viewPoint(for: point) { return mapped }
            return PreviewMapping.viewPoint(for: point, imageSize: imageSize, in: screenSize)
        }
        return ScreenWord(topLeft: corners[0], topRight: corners[1], bottomRight: corners[2], bottomLeft: corners[3])
    }

    #if DEBUG
    /// Simulator: read the still page once, then keep handing that reading to
    /// the tracker as the camera would.
    private func readStillPage() async {
        guard isReading, access == .unavailable, let page = still ?? StillFrame.page() else { return }
        let words = await TextRecognizer().recognize(page)
        let size = CGSize(width: page.width, height: page.height)
        while !Task.isCancelled {
            reader.ingest(words, imageSize: size)
            try? await Task.sleep(for: .seconds(0.3))
        }
    }
    #endif

    /// A small glass pill at the top: "Point at any word." until words are
    /// found, then "Tap a word".
    @ViewBuilder private var hint: some View {
        if access == .granted || access == .unavailable {
            Text(hasWords ? "Tap a word" : "Point at any word.")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.ink)
                .contentTransition(.opacity)
                .padding(.horizontal, Space.s4)
                .padding(.vertical, Space.s2)
                .glassEffect(in: .capsule)
                .padding(.top, Space.s2)
                .animation(.smooth, value: hasWords)
        }
    }

    /// Camera denied: a calm prompt on paper. Search and settings still work.
    private var deniedPrompt: some View {
        VStack(spacing: Space.s6) {
            Text("Orior needs the camera to read words.")
                .oriorText(.body)
                .foregroundStyle(.ink)
                .multilineTextAlignment(.center)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            .tint(.ink)
        }
        .padding(.horizontal, Space.s10)
    }

    /// Search bottom-left, settings bottom-right; never a third control.
    private var cornerButtons: some View {
        HStack {
            GlassCircleButton(title: "Search", systemImage: "magnifyingglass", size: ControlSize.cameraButton) {
                model.path.append(.search)
            }
            Spacer()
            GlassCircleButton(title: "Settings", systemImage: "gearshape", size: ControlSize.cameraButton) {}
                .disabled(true)  // Settings lands in milestone 14.
        }
        // `shadow-glass` lifts the buttons off the moving camera image.
        .shadow(color: Color(red: 27 / 255, green: 24 / 255, blue: 20 / 255).opacity(0.12), radius: 16, y: 8)
        .padding(.horizontal, Space.s6)
    }
}
