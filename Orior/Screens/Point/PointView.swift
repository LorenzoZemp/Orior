import SwiftUI

/// The launch screen: the live camera, with search and settings in the corners.
///
/// Vision reads the page about seven times a second and every content word gets
/// a highlight; tapping one lifts it into the word sheet. Reading pauses while
/// the sheet is up.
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
    @State private var access = CameraAccess.current
    @State private var camera = CameraSession()
    /// The latest words read, from the camera or the still page.
    @State private var recognized: RecognizedFrame?
    #if DEBUG
    @State private var still: CGImage?
    #endif

    private var cameraShouldRun: Bool {
        access == .granted && model.path.isEmpty && !model.isExploring && scenePhase == .active
    }

    private var isReading: Bool { cameraShouldRun && model.sheet == nil }
    private var hasWords: Bool { !(recognized?.words.isEmpty ?? true) }

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            switch access {
            case .granted:
                CameraPreview(session: camera.captureSession)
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
            if let recognized {
                WordHighlights(frame: recognized, liftNamespace: liftNamespace, onTap: lift)
                    // Kept (hidden) under the sheet so it can zoom back into its word.
                    .opacity(model.sheet == nil ? 1 : 0)
            }
        }
        .overlay(alignment: .bottom) { cornerButtons }
        .overlay(alignment: .top) { hint }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .task {
            if access == .undetermined { access = await CameraAccess.request() }
            #if DEBUG
            if access == .unavailable, let page = StillFrame.page() {
                still = page
                model.frozenFrame = page
                let words = await TextRecognizer().recognize(page)
                recognized = RecognizedFrame(words: words, imageSize: CGSize(width: page.width, height: page.height))
            }
            #endif
        }
        .task {
            // One listener for the whole life of Point.
            for await frame in camera.recognizedFrames {
                recognized = frame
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
        .onChange(of: isReading, initial: true) {
            camera.setRecognizing(isReading)
            // Coming back to the page: drop marks left from before.
            if isReading, access == .granted { recognized = nil }
        }
        .onChange(of: scenePhase) {
            // They may have changed camera access in Settings.
            if scenePhase == .active { access = CameraAccess.current }
        }
    }

    /// Lifts a tapped word into the sheet: the overlay rises from the word
    /// while the sheet zooms out of its highlight.
    private func lift(_ word: RecognizedWord, from frame: CGRect, sourceID: String) {
        let senses = WordLookup(store: store).headwords(for: word.text)
        model.lift = LiftEvent(text: word.text, frame: frame)
        model.show(senses, written: word.text, sourceID: sourceID)
    }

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
