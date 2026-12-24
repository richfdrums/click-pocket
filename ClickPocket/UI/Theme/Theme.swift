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

struct Palette {
    /// The page, a panel over it, text, and quieter text.
    var wood, wood2, ivory, dim: Color
    /// Record while it's on, and what deletes.
    var danger: Color
    /// Play and the beat playing now, and nothing else; and what's drawn on it.
    var live, onLive: Color
    /// The groove's pads, one colour each (Stem Studio's stem colours: drums, vocals, bass,
    /// guitar, piano, other).
    var pads: [Color]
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
        wood: Color(hex: 0x231915), wood2: Color(hex: 0x2E211B),
        ivory: Color(hex: 0xF0E6D4), dim: Color(hex: 0xAB9A88),
        danger: Color(hex: 0xE2735C),
        live: Color(hex: 0xD9A441), onLive: Color(hex: 0x2A1C0E),
        pads: hexes(0xE9C85A, 0xF08A6C, 0x7FB2D9, 0x9CCF83, 0xC9A5E6, 0x84D1C4))

    static let midnight = Palette(
        wood: Color(hex: 0x0B0B0D), wood2: Color(hex: 0x141416),
        ivory: Color(hex: 0xECECF0), dim: Color(hex: 0x8F8F98),
        danger: Color(hex: 0xFF5F57),
        live: Color(hex: 0x7FA3F5), onLive: Color(hex: 0x0B0B0D),
        pads: hexes(0xFFCC4D, 0xFF7A66, 0x64A8FF, 0x6FD36F, 0xBF8CFF, 0x5AD8C8))

    static let synthwave = Palette(
        wood: Color(hex: 0x14062B), wood2: Color(hex: 0x1D0A3B),
        ivory: Color(hex: 0xFBEAFF), dim: Color(hex: 0xB496DA),
        danger: Color(hex: 0xFF8C2A),
        live: Color(hex: 0x2DE2E6), onLive: Color(hex: 0x14062B),
        pads: hexes(0xFFD319, 0xFF3FA4, 0x2DE2E6, 0xFF901F, 0xA66BFF, 0x00F5D4))
}

/// The theme in use, read by every view (the root view rebuilds when it changes).
enum Theme {
    nonisolated(unsafe) static var current = Palette.rosewood
    nonisolated(unsafe) static var id = ThemeID.rosewood

    static var ivory: Color { current.ivory }
    static var dim: Color { current.dim }
    static var danger: Color { current.danger }
    static var live: Color { current.live }
    static var onLive: Color { current.onLive }
    /// The page, and a panel over it.
    static var ground: Color { current.wood }
    static var surface: Color { current.wood2 }
    /// Pad `i`'s colour, and the lighter tint its hits are drawn in.
    static func pad(_ i: Int) -> Color { current.pads[i % current.pads.count] }
    static func hit(_ pad: Int) -> Color { self.pad(pad).mixed(with: ivory, 0.45) }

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
