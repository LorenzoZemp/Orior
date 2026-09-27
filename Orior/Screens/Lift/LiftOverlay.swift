import SwiftUI

/// The lift: the word is redrawn in New York exactly over the printed word,
/// then eases upward and fades as the sheet rises out of the same spot.
///
/// It sits in the root view's overlay, so it passes beneath the sheet's glass
/// rather than over it; the sheet's own zoom carries the word the rest of the way.
struct LiftOverlay: View {
    let event: LiftEvent

    @Environment(AppModel.self) private var model
    @State private var lifted = false

    /// Slow ease-out with no bounce, per the design's motion rules.
    static let animation = Animation.easeOut(duration: 0.55)

    var body: some View {
        GeometryReader { proxy in
            // The event's frame is in global coordinates; this view may not start at 0.
            let origin = proxy.frame(in: .global).origin
            Text(verbatim: event.text)
                .font(.system(size: max(event.frame.height * 0.8, 12), design: .serif))
                .foregroundStyle(Color(red: 43 / 255, green: 35 / 255, blue: 29 / 255))
                .fixedSize()
                .scaleEffect(lifted ? 1.3 : 1)
                .position(x: event.frame.midX - origin.x,
                          y: event.frame.midY - origin.y - (lifted ? 48 : 0))
                .opacity(lifted ? 0 : 1)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: event.id) {
            withAnimation(Self.animation) { lifted = true }
            try? await Task.sleep(for: .seconds(0.6))
            if model.lift?.id == event.id { model.lift = nil }
        }
    }
}
