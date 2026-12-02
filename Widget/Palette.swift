import SwiftUI
import UIKit

/// Helpy's habit tones (`settings/_colors-palette.scss`, `$habit-tones`): one hue per habit, cycled.
enum Palette {
    static let tones: [Color] = [
        Color(hex: 0x63ADA9),
        Color(hex: 0xAD76A3),
        Color(hex: 0x7CAE95),
        Color(hex: 0x9884C9),
        Color(hex: 0xB75A5A),
        Color(light: 0x9B7438, dark: 0xC09A5F),
    ]

    static let background = Color(light: 0xF4F1EC, dark: 0x1C1B22)
    static let failure = Color(hex: 0x3A0A0A)

    static func tone(at index: Int) -> Color {
        tones[index % tones.count]
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        let channel = { (shift: UInt32) in CGFloat((hex >> shift) & 0xFF) / 255 }
        self.init(red: channel(16), green: channel(8), blue: channel(0), alpha: 1)
    }
}
