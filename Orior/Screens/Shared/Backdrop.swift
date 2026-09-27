import SwiftUI

/// The background behind Search and Explore: the frozen camera frame, blurred
/// and dimmed, or plain paper when there's no frame yet. Never a live feed,
/// which would cost battery.
struct Backdrop: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            Color.paper
            if let frame = model.frozenFrame {
                Image(decorative: frame, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 30)
                    .overlay(Color.paper.opacity(0.55))
            }
        }
        .ignoresSafeArea()
    }
}
