import SwiftUI

/// The launch screen. Until the camera arrives (milestone 10) it's plain paper
/// with the hint and the two corner buttons. Debug builds add a printed sample
/// page whose highlighted words lift into the sheet, for tuning the lift.
struct PointView: View {
    let liftNamespace: Namespace.ID

    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            #if DEBUG
            SamplePage(liftNamespace: liftNamespace)
            #else
            // TODO(milestone 10): the camera preview replaces this placeholder.
            Text("Point at any word.")
                .oriorText(.caption)
                .foregroundStyle(.inkMuted)
            #endif
        }
        .overlay(alignment: .bottom) { cornerButtons }
        #if DEBUG
        .overlay(alignment: .top) {
            // Shown while several words are highlighted.
            Text("Tap a word")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.ink)
                .padding(.horizontal, Space.s4)
                .padding(.vertical, Space.s2)
                .glassEffect(in: .capsule)
                .padding(.top, Space.s2)
        }
        #endif
        .toolbarVisibility(.hidden, for: .navigationBar)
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
