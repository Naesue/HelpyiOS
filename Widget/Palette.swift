import HelpyCore
import SwiftUI
import UIKit

/// Helpy's colours, copied from its SCSS (`vault/.obsidian/sass/`) because SCSS can't run here.
/// `scripts/check-helpy-bridge.mjs` compiles each source with Helpy's own Sass and names every
/// value here that drifted, so a mirrored line keeps the `0x` hex or number it has.
enum Palette {
    /// `$habit-tones` (`settings/_colors-palette.scss`): one hue per habit, cycled.
    static let tones: [Color] = [
        Color(hex: 0x63ADA9),
        Color(hex: 0xAD76A3),
        Color(hex: 0x7CAE95),
        Color(hex: 0x9884C9),
        Color(hex: 0xB75A5A),
        Color(light: 0x9B7438, dark: 0xC09A5F),
    ]

    /// `$importance-palette` (`settings/_colors-importance.scss`), importance 0 to 4. The same in
    /// both themes: Helpy built it for a task row that stays light.
    static let importance: [Importance] = [
        Importance(base: 0xE0DEE6, accent: 0xB6BFD1, face: 0x8B85B1, side: 0x8B85B1),
        Importance(base: 0xD2E4EB, accent: 0x5DBDE4, face: 0x1E7193, side: 0x439FC5),
        Importance(base: 0xD7DDDA, accent: 0x76BABC, face: 0x3C7B87, side: 0x67949D),
        Importance(base: 0xF8DBB2, accent: 0xF1B76A, face: 0xEDA545, side: 0xF1B76A),
        Importance(base: 0xEEDBDB, accent: 0xE57695, face: 0xBB687F, side: 0xC27A8E),
    ]

    /// `$helpy-paper-light` / `$helpy-paper-dark` (`settings/_colors-semantic.scss`).
    static let paper = Color(light: 0xEDE6DD, dark: 0x26232D)
    /// Ink on the paper: `$helpy-ink-light` / `$helpy-ink-dark`.
    static let ink = Color(light: 0x575279, dark: 0xD9D4E8)
    /// A task's title on its importance tint, which stays light: `$neutrals-grey-500`
    /// (`settings/_tokens-figma.generated.scss`), as on Helpy's `.task-item`.
    static let titleInk = Color(hex: 0x463C77)
    /// Secondary ink: `$helpy-ink-muted-light` / `$helpy-ink-muted-dark`.
    static let mutedInk = Color(light: 0x5C5779, dark: 0xA79CB0)
    /// The line between a card and the paper: `$helpy-line-light` / `$helpy-line-dark`.
    static let hairline = Color(light: 0xDDD5C4, dark: 0x3D382E)
    /// The agenda's now line: `$helpy-rose`.
    static let nowLine = Color(hex: 0xB75A5A)
    /// A ticked task's disc in her task rows (`.status-toggle--done` in `_task-row.scss`):
    /// `$helpy-teal`, its check `$neutrals-light-100` (`settings/_tokens-figma.generated.scss`).
    static let done = Color(hex: 0x4A9A95)
    static let onDone = Color(hex: 0xF4F0ED)

    static let background = Color(light: 0xF4F1EC, dark: 0x1C1B22)
    static let failure = Color(hex: 0x3A0A0A)

    static func tone(at index: Int) -> Color {
        tones[index % tones.count]
    }

    /// One importance level's colours: the tint's `base`, the `accent` its gradient runs from, the
    /// `face` of its ring, and the `side` tab a task row starts with (`side-b`).
    struct Importance {
        let base: Color
        let accent: Color
        let face: Color
        let side: Color

        init(base: UInt32, accent: UInt32, face: UInt32, side: UInt32) {
            self.base = Color(hex: base)
            self.accent = Color(hex: accent)
            self.face = Color(hex: face)
            self.side = Color(hex: side)
        }
    }

    /// « Choisir une tâche » in the app.
    enum Choose {
        /// The « En cours » band's wash, from `paint` to `pale`: `$note-now-paint`, `$note-now-pale`
        /// (`settings/_colors-lavis.scss`).
        static let bandPaint = Color(light: 0xF7E2B4, dark: 0x4A3F3C)
        static let bandPale = Color(light: 0xFBF0DA, dark: 0x383244)
        /// « En retard »'s header, Aujourd'hui's `--text-error`: the theme's red in light, Helpy's
        /// `$helpy-error-dark` in dark.
        static let lateInk = Color(light: 0xA55095, dark: 0xCD7ABD)
        /// A lateness block's badge (`.helpy-divider__label`): `$neutrals-grey-300`.
        static let rankBadge = Color(hex: 0x8B85B1)
        /// Its rule: `$neutrals-light-500`.
        static let rankRule = Color(hex: 0xD1BABE)
    }

    /// Obsidian's « + » on the phone (`.helpy-global-nav__add`): `nav-add-paint` (`tools/_mixins.scss`),
    /// a gradient at `angle` degrees from `paint` to `paintDeep`, the wash's inner pool of `pool`
    /// at `poolStrength` over `poolWidth`, and a white « + ».
    enum AddButton {
        /// `$nav-add-paint`
        static let paint = Color(hex: 0x8FBAC2)
        /// `$nav-add-paint-deep`
        static let paintDeep = Color(hex: 0x5B8B96)
        /// `$nav-add-angle`
        static let angle = 138.0
        /// `$nav-add-pool`
        static let pool = Color(hex: 0x2D4A50)
        /// `$wash-pool`
        static let poolStrength = 0.1
        /// `$wash-pool-width`, in points.
        static let poolWidth = 5.0
        /// `$accent-highlight-text`
        static let ink = Color(hex: 0xFFFFFF)
    }

    /// Helpy's pills: a `$pill-variants` tier (`settings/_colors-palette.scss`), painted as `pill-look`
    /// paints it (`tools/_mixins.scss`): the light stop moved `soften` toward the deep one, the
    /// gradient at `angle` degrees ending at `endAt`, in white ink.
    enum Pill {
        struct Tone {
            let from: Color
            let to: Color
        }

        /// « En retard ».
        static let overdue = Tone(from: Color(hex: 0xDA8686), to: Color(hex: 0xB67084))
        /// A deadline 0 to 3 days away.
        static let fresh = Tone(from: Color(hex: 0xA2B3AC), to: Color(hex: 0x63ADA9))
        /// 4 to 7 days away.
        static let cool = Tone(from: Color(hex: 0x83ABB4), to: Color(hex: 0x64919B))
        /// 8 days or more.
        static let frost = Tone(from: Color(hex: 0xB6BFD1), to: Color(hex: 0xB0A9C8))
        /// `$pill-tone-soften`
        static let soften = 0.5
        /// `$tone-angle`
        static let angle = 138.0
        /// `$tone-end-at`
        static let endAt = 0.91
        /// `$tone-ink`
        static let ink = Color(hex: 0xFFFFFF)

        /// The tone of a tier Helpy names in her day; one the app does not mirror fails loud.
        static func tone(named tier: String) throws -> Tone {
            let tones = ["overdue": overdue, "fresh": fresh, "cool": cool, "frost": frost]
            guard let tone = tones[tier] else { throw HelpyError.pillTierUnknown(tier) }
            return tone
        }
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
