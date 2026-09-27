import SwiftUI

/// Orior's GlassButton: a round Liquid Glass button holding one SF Symbol.
/// 56pt over the camera, 44pt elsewhere. The glass is applied to an exactly
/// sized circle, because `.buttonStyle(.glass)` sizes itself to the symbol.
struct GlassCircleButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    var size: CGFloat = ControlSize.navButton
    var role: ButtonRole?
    /// Lets the glass morph when the same button moves within a
    /// `GlassEffectContainer` (Explore's back button).
    var glassID: String?
    var glassNamespace: Namespace.ID?
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            Image(systemName: systemImage)
                .font(size > ControlSize.navButton ? .title3 : .body)
                .foregroundStyle(.ink)
                .frame(width: size, height: size)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .modifier(GlassIdentity(id: glassID, namespace: glassNamespace))
        .accessibilityLabel(Text(title))
    }
}

private struct GlassIdentity: ViewModifier {
    let id: String?
    let namespace: Namespace.ID?

    func body(content: Content) -> some View {
        if let id, let namespace {
            content.glassEffectID(id, in: namespace)
        } else {
            content
        }
    }
}
