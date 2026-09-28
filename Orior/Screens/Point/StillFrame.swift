#if DEBUG
import SwiftUI

/// A printed page rendered as an image, standing in for the camera where there
/// is none (Simulator, tests). It goes through the same Vision pipeline as real
/// camera frames, and doubles as the frozen backdrop. Debug builds only.
enum StillFrame {
    /// The printed text. `-OriorStillText salary` prints just that, which is
    /// how a single word held up to the camera (auto-lift) is tested.
    static var text: String {
        UserDefaults.standard.string(forKey: "OriorStillText") ?? """
            It is said that the soldiers of Rome were given a salary, and that the word \
            keeps a faint memory of salt. Language holds its history quietly, in plain sight.
            """
    }

    /// The page on a dark table, at the size and scale of an iPhone 17 Pro screen.
    @MainActor static func page() -> CGImage? {
        let page = Text(verbatim: text)
            .font(.system(size: 19, design: .serif))
            .lineSpacing(10)
            .foregroundStyle(Color(red: 43 / 255, green: 35 / 255, blue: 29 / 255))
            .padding(.horizontal, 34)
            .padding(.vertical, 40)
            .frame(width: 342)
            .background(Color(red: 234 / 255, green: 226 / 255, blue: 208 / 255))
            .rotationEffect(.degrees(angle))
            .frame(width: 402, height: 874)
            .background(Color(red: 20 / 255, green: 17 / 255, blue: 16 / 255))
        let renderer = ImageRenderer(content: page)
        renderer.scale = scale
        return renderer.cgImage
    }

    static let scale: CGFloat = 3

    /// How far the page is turned. `-OriorStillAngle 30` checks that
    /// highlights tilt with the words.
    static var angle: Double {
        UserDefaults.standard.object(forKey: "OriorStillAngle") == nil ? -2 : UserDefaults.standard.double(forKey: "OriorStillAngle")
    }
}
#endif
