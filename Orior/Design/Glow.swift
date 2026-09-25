import SwiftUI

/// The soft glows that constellation nodes use instead of borders.
/// Glows appear nowhere else in the app.
///
/// Each glow is one or two shadows with no offset: a tight core and a wide bloom.
/// A CSS blur of N px looks roughly like a SwiftUI shadow radius of N / 2,
/// so the radii below are half the design-system values. Tune by eye on device.
enum Glow {
    case rubric     // current word
    case gilt       // oldest root
    case verdigris  // satellites
    case ink        // other spine nodes

    fileprivate struct Layer {
        let color: Color
        let radius: CGFloat
    }

    fileprivate var layers: [Layer] {
        switch self {
        case .rubric:
            let c = Color(red: 208 / 255, green: 104 / 255, blue: 90 / 255)
            return [Layer(color: c.opacity(0.45), radius: 3), Layer(color: c.opacity(0.35), radius: 13)]
        case .gilt:
            let c = Color(red: 214 / 255, green: 180 / 255, blue: 86 / 255)
            return [Layer(color: c.opacity(0.45), radius: 3), Layer(color: c.opacity(0.35), radius: 13)]
        case .verdigris:
            let c = Color(red: 134 / 255, green: 185 / 255, blue: 184 / 255)
            return [Layer(color: c.opacity(0.22), radius: 8)]
        case .ink:
            let c = Color(red: 239 / 255, green: 232 / 255, blue: 219 / 255)
            return [Layer(color: c.opacity(0.07), radius: 9)]
        }
    }
}

private struct GlowModifier: ViewModifier {
    let glow: Glow

    func body(content: Content) -> some View {
        let layers = glow.layers
        // A single-layer glow repeats its only layer with zero opacity so the
        // view tree has the same shape for every glow.
        let core = layers[0]
        let bloom = layers.count > 1 ? layers[1] : Glow.Layer(color: .clear, radius: 0)
        content
            .shadow(color: core.color, radius: core.radius)
            .shadow(color: bloom.color, radius: bloom.radius)
    }
}

extension View {
    /// Adds a constellation glow behind the view. Use on constellation nodes only.
    func glow(_ glow: Glow) -> some View {
        modifier(GlowModifier(glow: glow))
    }
}
