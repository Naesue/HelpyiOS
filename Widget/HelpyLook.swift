import SwiftUI
import UIKit

// Helpy's look shared by the tiles and the app's « Choisir une tâche ».

/// The base with a 38 % accent wash from the top left (CSS `linear-gradient(120deg, …, transparent 72%)`).
struct Tint: View {
    let colours: Palette.Importance

    var body: some View {
        colours.base.overlay(
            LinearGradient(stops: [.init(color: colours.accent.opacity(0.38), location: 0), .init(color: colours.accent.opacity(0), location: 0.72)],
                           startPoint: UnitPoint(x: -0.09, y: 0.16), endPoint: UnitPoint(x: 1.09, y: 0.84))
        )
    }
}

/// Inks on a tint, the same in both themes.
enum TintInk {
    static let title = Palette.titleInk
    /// The light theme's muted ink, since the tint stays light.
    static let muted = Color(uiColor: UIColor(Palette.mutedInk).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)))
    static let soft = Color.white.opacity(0.7)
    static let onButton = Color.white
}

/// Helpy's `Pill` in a `$pill-variants` tier (`DatePill`'s « En retard », « Continuer »'s DURING
/// pill), painted as its `pill-look` mixin paints it, white ink with its shadow.
struct TonePill<Content: View>: View {
    let tone: Palette.Pill.Tone
    let height: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .foregroundStyle(Palette.Pill.ink)
            .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
            .padding(.horizontal, height * 0.4).frame(height: height)
            .background(gradient, in: Capsule())
    }

    /// The light stop moved `soften` toward the deep one, at `angle` degrees, ending at `endAt`.
    private var gradient: LinearGradient {
        let radians = Palette.Pill.angle * .pi / 180
        let (dx, dy) = (sin(radians) / 2, -cos(radians) / 2)
        let light = Color(uiColor: UIColor(tone.from).mixed(with: UIColor(tone.to), by: Palette.Pill.soften))
        return LinearGradient(stops: [.init(color: light, location: 0), .init(color: tone.to, location: Palette.Pill.endAt)],
                              startPoint: UnitPoint(x: 0.5 - dx, y: 0.5 - dy), endPoint: UnitPoint(x: 0.5 + dx, y: 0.5 + dy))
    }
}

extension UIColor {
    /// This colour moved `weight` of the way toward `other`, channel by channel in sRGB.
    func mixed(with other: UIColor, by weight: Double) -> UIColor {
        let (from, to) = (channels, other.channels)
        let blend = { (index: Int) in from[index] + (to[index] - from[index]) * weight }
        return UIColor(red: blend(0), green: blend(1), blue: blend(2), alpha: blend(3))
    }

    private var channels: [CGFloat] {
        var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue, alpha]
    }
}
