import SwiftUI

/// Helpy's faces, copied byte for byte from Helpy's `vault/_app/assets/fonts/` and listed in the
/// extension's `UIAppFonts`. The raw value is the PostScript name `Font.custom` looks up.
enum HelpyFont: String, CaseIterable {
    case text = "AtkinsonHyperlegible-Regular"
    case bold = "AtkinsonHyperlegible-Bold"
    /// The timeline's hour labels.
    case hour = "Fraunces-Medium"

    /// Widgets have a fixed size, so the type does not follow Dynamic Type.
    func size(_ points: CGFloat) -> Font {
        .custom(rawValue, fixedSize: points)
    }
}
