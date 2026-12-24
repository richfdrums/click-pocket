import SwiftUI
import UIKit

// Stem Studio's themes (its appleshared/Theme.swift, from the web app's style.css and
// themes.css): the colour tokens of each, and each theme's own look. Rosewood is the default.
// `Theme.current` is the one in use, and the root view rebuilds when it changes, so views read
// `Theme.x` as constants.

enum ThemeID: String, CaseIterable, Identifiable {
    case rosewood, synthwave, midnight
    var id: String { rawValue }

    var name: String {
        switch self {
        case .rosewood: "Rosewood"
        case .synthwave: "Synthwave"
        case .midnight: "Midnight"
        }
    }

    var blurb: String {
        switch self {
        case .rosewood: "Warm wood and brass."
        case .synthwave: "Deep violet and neon."
        case .midnight: "Near-black, with a navy accent."
        }
    }
}

/// How a theme's controls are drawn.
enum Look {
    case plain  // rounded (Rosewood, Midnight)
    case glow  // rounded, with neon glow (Synthwave)
}

struct Palette {
    var wood, wood2, wood3, grain, ivory, dim: Color
    var brass, brassHi, brassLo, brassSh, danger: Color
    var onAccent, onDanger: Color
    /// Play and the beat playing now, and nothing else; and what's drawn on it.
    var live, onLive: Color
    /// The groove's pads, one colour each (Stem Studio's stem colours: drums, vocals, bass,
    /// guitar, piano, other), and the text on them (its --on-color).
    var pads: [Color]
    var onPad: Color
    var look: Look = .plain
    /// The playhead's colour, else the accent.
    var playhead: Color? = nil
}

extension Palette {
    private static func hexes(_ values: UInt32...) -> [Color] { values.map { Color(hex: $0) } }

    static func of(_ id: ThemeID) -> Palette {
        switch id {
        case .rosewood: rosewood
        case .synthwave: synthwave
        case .midnight: midnight
        }
    }

    static let rosewood = Palette(
        wood: Color(hex: 0x231915), wood2: Color(hex: 0x2E211B), wood3: Color(hex: 0x3A2A22),
        grain: Color(hex: 0x4B382D), ivory: Color(hex: 0xF0E6D4), dim: Color(hex: 0xAB9A88),
        brass: Color(hex: 0xD9A441), brassHi: Color(hex: 0xF0C46A), brassLo: Color(hex: 0xA97A25),
        brassSh: Color(hex: 0x7A5418), danger: Color(hex: 0xE2735C),
        onAccent: Color(hex: 0x2A1C0E), onDanger: Color(hex: 0x2A1208),
        live: Color(hex: 0xD9A441), onLive: Color(hex: 0x2A1C0E),
        pads: hexes(0xE9C85A, 0xF08A6C, 0x7FB2D9, 0x9CCF83, 0xC9A5E6, 0x84D1C4), onPad: Color(hex: 0x231915))

    static let midnight = Palette(
        wood: Color(hex: 0x0B0B0D), wood2: Color(hex: 0x141416), wood3: Color(hex: 0x1F1F23),
        grain: Color(hex: 0x2E2E34), ivory: Color(hex: 0xECECF0), dim: Color(hex: 0x8F8F98),
        brass: Color(hex: 0x112A63), brassHi: Color(hex: 0x3A62C0), brassLo: Color(hex: 0x0A1B42),
        brassSh: Color(hex: 0x050E24), danger: Color(hex: 0xFF5F57),
        onAccent: Color(hex: 0x9FB4E0), onDanger: Color(hex: 0x2A0503),
        live: Color(hex: 0x7FA3F5), onLive: Color(hex: 0x0B0B0D),
        pads: hexes(0xFFCC4D, 0xFF7A66, 0x64A8FF, 0x6FD36F, 0xBF8CFF, 0x5AD8C8), onPad: Color(hex: 0x0B0B0D))

    static let synthwave = Palette(
        wood: Color(hex: 0x14062B), wood2: Color(hex: 0x1D0A3B), wood3: Color(hex: 0x2B1253),
        grain: Color(hex: 0x47207E), ivory: Color(hex: 0xFBEAFF), dim: Color(hex: 0xB496DA),
        brass: Color(hex: 0xFF2EA6), brassHi: Color(hex: 0xFF7DCF), brassLo: Color(hex: 0xB0137A),
        brassSh: Color(hex: 0x6A0A4A), danger: Color(hex: 0xFF8C2A),
        onAccent: Color(hex: 0x1A0420), onDanger: Color(hex: 0x2A0E00),
        live: Color(hex: 0x2DE2E6), onLive: Color(hex: 0x14062B),
        pads: hexes(0xFFD319, 0xFF3FA4, 0x2DE2E6, 0xFF901F, 0xA66BFF, 0x00F5D4), onPad: Color(hex: 0x14062B),
        look: .glow, playhead: Color(hex: 0x2DE2E6))
}

/// The theme in use, read by every view (the root view rebuilds when it changes).
enum Theme {
    nonisolated(unsafe) static var current = Palette.rosewood
    nonisolated(unsafe) static var id = ThemeID.rosewood

    static var wood: Color { current.wood }
    static var wood2: Color { current.wood2 }
    static var wood3: Color { current.wood3 }
    static var grain: Color { current.grain }
    static var ivory: Color { current.ivory }
    static var dim: Color { current.dim }
    static var brass: Color { current.brass }
    /// The accent as text or a ring: lighter, as the accent can be dark (Midnight).
    static var brassHi: Color { current.brassHi }
    static var danger: Color { current.danger }
    static var onAccent: Color { current.onAccent }
    static var live: Color { current.live }
    static var onLive: Color { current.onLive }
    /// The page, and a panel over it.
    static var ground: Color { current.wood }
    static var surface: Color { current.wood2 }
    static var look: Look { current.look }
    static var playhead: Color { current.playhead ?? current.brassHi }
    /// Pad `i`'s colour.
    static func pad(_ i: Int) -> Color { current.pads[i % current.pads.count] }

    /// Corners.
    static let radius: CGFloat = 12

    /// A title or big number (the web's --font-title): Orbitron for Synthwave (a size down,
    /// it's wide), else Avenir Next Condensed.
    static func title(_ size: CGFloat) -> Font {
        switch id {
        case .synthwave: .custom("Orbitron-ExtraBold", size: size * 0.8)
        default: .custom("AvenirNextCondensed-Bold", size: size)
        }
    }

    enum Numeral { case accent, beat, tempo }

    /// A big number: heavy for the accented beat, medium for the others, between them for the
    /// tempo. Orbitron is wide, so it's a size down.
    static func numeral(_ kind: Numeral, _ size: CGFloat) -> Font {
        let (name, scale) = numeralFace(kind)
        return .custom(name, fixedSize: size * scale)
    }

    /// How wide a number is in that face at size 1, its digits all one width.
    static func numeralWidth(_ number: Int, _ kind: Numeral) -> CGFloat {
        let (name, scale) = numeralFace(kind)
        if let known = widths[name]?[number] { return known * scale }
        // Measured large, where rounding doesn't show.
        guard let face = UIFont(name: name, size: 100) else { return 0 }
        let digits = face.fontDescriptor.addingAttributes([.featureSettings: [[
            UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
            UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector,
        ]]])
        let text = NSAttributedString(string: "\(number)", attributes: [.font: UIFont(descriptor: digits, size: 100)])
        let width = text.size().width / 100
        widths[name, default: [:]][number] = width
        return width * scale
    }

    /// The widths measured so far, by typeface: measuring is slow. Only views read them.
    nonisolated(unsafe) private static var widths: [String: [Int: CGFloat]] = [:]

    private static func numeralFace(_ kind: Numeral) -> (name: String, scale: CGFloat) {
        let (accent, beat, tempo) = switch id {
        case .synthwave: ("Orbitron-ExtraBold", "Orbitron-Medium", "Orbitron-Bold")
        default: ("AvenirNext-Heavy", "AvenirNext-Medium", "AvenirNext-DemiBold")
        }
        let scale: CGFloat = switch id {
        case .synthwave: kind == .tempo ? 0.86 : 0.74
        default: 1
        }
        let name = switch kind {
        case .accent: accent
        case .beat: beat
        case .tempo: tempo
        }
        return (name, scale)
    }

    /// The typeface for text (the web's --font).
    static let family = "Avenir Next"

    /// The navigation bars' titles and buttons in the text typeface (UIKit draws them).
    @MainActor
    static func styleBars() {
        let bar = UINavigationBar.appearance()
        if let title = UIFont(name: "AvenirNext-DemiBold", size: 17) { bar.titleTextAttributes = [.font: title] }
        if let large = UIFont(name: "AvenirNext-DemiBold", size: 34) { bar.largeTitleTextAttributes = [.font: large] }
        for state: UIControl.State in [.normal, .highlighted] {
            if let font = UIFont(name: "AvenirNext-Regular", size: 17) {
                UIBarButtonItem.appearance().setTitleTextAttributes([.font: font], for: state)
            }
        }
    }
}

/// The theme chosen on this device, remembered in UserDefaults. Changing it sets `Theme.current`.
@Observable @MainActor
final class ThemeStore {
    private(set) var id: ThemeID
    private static let key = "theme"

    /// A theme that's gone, as TG12345 and Portastudio 244 are, opens in Rosewood.
    init() {
        // A `-theme synthwave` launch argument overrides it (for screenshots).
        id = ThemeID(rawValue: UserDefaults.standard.string(forKey: Self.key) ?? "") ?? .rosewood
        Self.apply(id)
    }

    func set(_ id: ThemeID) {
        Self.apply(id)
        self.id = id
        UserDefaults.standard.set(id.rawValue, forKey: Self.key)
    }

    private static func apply(_ id: ThemeID) {
        Theme.current = Palette.of(id)
        Theme.id = id
        Theme.styleBars()
    }
}

extension Font {
    /// A text style in the theme's typeface, scaling with Dynamic Type as the system's does.
    static func ui(_ style: Font.TextStyle, _ weight: Font.Weight? = nil) -> Font {
        let size: CGFloat = switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
        let font = Font.custom(Theme.family, size: size, relativeTo: style)
        return font.weight(weight ?? (style == .headline ? .semibold : .regular))
    }

    /// A size of the frame's own in the theme's typeface, scaling as `style` does.
    static func ui(size: CGFloat, relativeTo style: Font.TextStyle, _ weight: Font.Weight) -> Font {
        Font.custom(Theme.family, size: size, relativeTo: style).weight(weight)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }

    /// CSS's color-mix(in srgb, self (1 - t), other t).
    func mixed(with other: Color, _ t: Double) -> Color {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        UIColor(self).getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        UIColor(other).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let m = { (a: CGFloat, b: CGFloat) in Double(a + (b - a) * t) }
        return Color(red: m(r1, r2), green: m(g1, g2), blue: m(b1, b2), opacity: m(a1, a2))
    }
}

/// The page behind everything: flat, but for Synthwave's sunset.
struct ThemedBackground: View {
    var body: some View {
        Group {
            switch Theme.id {
            case .synthwave:
                LinearGradient(stops: [.init(color: Theme.ground, location: 0.55),
                                       .init(color: Color(hex: 0x2C0A3F), location: 0.85),
                                       .init(color: Color(hex: 0x4A0D4A), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            default:
                Theme.ground
            }
        }
        .ignoresSafeArea()
    }
}

/// A control's surface in the theme, behind a label: a rounded face that fills with the accent
/// when lit (glowing for Synthwave).
/// `primary` is the accent key (Play); `lit` fills it with a colour (Record).
struct KeyBackground: View {
    var primary = false
    var pressed = false
    var lit: Color? = nil
    var round = false

    var body: some View {
        let p = Theme.current
        let shape = RoundedRectangle(cornerRadius: round ? 200 : Theme.radius)
        let fill = lit ?? (primary || pressed ? p.brass : p.wood3)
        shape.fill(fill)
            .overlay(shape.stroke(p.grain.opacity(primary || lit != nil ? 0 : 0.8), lineWidth: 1))
            .shadow(color: p.look == .glow && (primary || lit != nil || pressed) ? fill.opacity(0.65) : .clear, radius: 10)
    }

    /// The label's colour on this background.
    static func text(primary: Bool = false, pressed: Bool = false, lit: Color? = nil) -> Color {
        let p = Theme.current
        if lit != nil { return p.onDanger }
        return primary || pressed ? p.onAccent : p.brassHi
    }
}
