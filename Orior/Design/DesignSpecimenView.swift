import SwiftUI

/// A one-page check of the design tokens: colours, type, glass and glows.
/// It's the app's root until the camera screen exists (milestone 10), and stays
/// afterwards as a preview for tuning tokens.
struct DesignSpecimenView: View {
    private let swatches: [(String, Color)] = [
        ("paper", .paper), ("paperRaised", .paperRaised), ("ink", .ink),
        ("inkMuted", .inkMuted), ("hairline", .hairline), ("rubric", .rubric),
        ("rubricSoft", .rubricSoft), ("verdigris", .verdigris), ("gilt", .gilt),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: Space.s6) {
                typeSample
                Rectangle().fill(.hairline).frame(width: 32, height: 1)
                swatchGrid
                glowSample
                controls
            }
            .padding(Space.s4)
        }
        .background(.paper)
        .foregroundStyle(.ink)
    }

    private var typeSample: some View {
        VStack(spacing: Space.s2) {
            Text(verbatim: "English · noun").oriorText(.label).foregroundStyle(.inkMuted)
            Text(verbatim: "salary").oriorText(.headword)
            Text(verbatim: "Saved").oriorText(.title)
            Text(verbatim: "salārium").oriorText(.nodeForm).italic()
            Text(verbatim: "Fixed pay for regular work.").oriorText(.body).foregroundStyle(.inkMuted)
            Text(verbatim: "Camera images never leave your iPhone.").oriorText(.caption).foregroundStyle(.inkMuted)
        }
        .padding(.top, Space.s10)
    }

    private var swatchGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.s2), count: 3), spacing: Space.s2) {
            ForEach(swatches, id: \.0) { name, color in
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: Radius.sm)
                        .fill(color)
                        .frame(height: 44)
                        .overlay(RoundedRectangle(cornerRadius: Radius.sm).stroke(.hairline))
                    Text(verbatim: name).oriorText(.caption).foregroundStyle(.inkMuted)
                }
            }
        }
    }

    private var glowSample: some View {
        HStack(spacing: Space.s4) {
            node("sāl", glow: .gilt, color: .gilt)
            node("salary", glow: .rubric, color: .ink)
            node("sauce", glow: .verdigris, color: .verdigris)
        }
        .padding(.vertical, Space.s4)
    }

    private func node(_ form: String, glow: Glow, color: Color) -> some View {
        Text(verbatim: form)
            .oriorText(.nodeForm)
            .foregroundStyle(color)
            .frame(width: 96, height: 56)
            .background(.paperRaised, in: .rect(cornerRadius: Radius.md))
            .glow(glow)
    }

    private var controls: some View {
        HStack {
            Button("Search", systemImage: "magnifyingglass") {}
                .labelStyle(.iconOnly)
                .font(.title3)
                .frame(width: ControlSize.cameraButton, height: ControlSize.cameraButton)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            Spacer()
            Toggle("Haptics", isOn: .constant(true)).labelsHidden().tint(.verdigris)
            Spacer()
            Button("Settings", systemImage: "gearshape") {}
                .labelStyle(.iconOnly)
                .font(.title3)
                .frame(width: ControlSize.cameraButton, height: ControlSize.cameraButton)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
        }
        .tint(.ink)
    }
}

#Preview("Light") { DesignSpecimenView().preferredColorScheme(.light) }
#Preview("Dark") { DesignSpecimenView().preferredColorScheme(.dark) }
