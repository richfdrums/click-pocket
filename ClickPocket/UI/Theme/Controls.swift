import SwiftUI

/// The theme's button: a rounded face (glowing for Synthwave) or a hardware key that sinks
/// while held. `primary` is the accent key (Play); `latched` holds a key down (Play while
/// playing); `lit` fills it with a colour (Record while recording).
struct KeyButtonStyle: ButtonStyle {
    var primary = false
    var latched = false
    var lit: Color? = nil
    var round = false

    func makeBody(configuration: Configuration) -> some View {
        Key(configuration: configuration, primary: primary, latched: latched, lit: lit, round: round)
    }

    private struct Key: View {
        let configuration: Configuration
        let primary: Bool
        let latched: Bool
        let lit: Color?
        let round: Bool
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            let pressed = configuration.isPressed
            let sinks = Theme.look == .keys && (pressed || latched)
            configuration.label
                .padding(.horizontal, round ? 0 : 12)
                .padding(.vertical, round ? 0 : 6)
                .foregroundStyle(KeyBackground.text(primary: primary, pressed: pressed, lit: lit))
                .background(KeyBackground(primary: primary, pressed: pressed, latched: latched, lit: lit, round: round))
                .offset(y: sinks ? 2 : 0)
                .scaleEffect(pressed && Theme.look != .keys ? 0.96 : 1)
                .opacity(enabled ? 1 : 0.4)
                .animation(.easeOut(duration: 0.1), value: pressed)
        }
    }
}

extension ButtonStyle where Self == KeyButtonStyle {
    static var key: KeyButtonStyle { KeyButtonStyle() }
}

/// One of a few choices, as a row of keys: the chosen one filled with the accent, or on the
/// hardware themes latched down with its legend lit.
struct KeySegmented<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String
    var height: CGFloat = 36

    var body: some View {
        let p = Theme.current
        HStack(spacing: p.look == .keys ? 6 : 2) {
            ForEach(options, id: \.self) { option in
                let on = option == selection
                Button { selection = option } label: {
                    Text(label(option))
                        .font(Theme.legendCaps ? .ui(.footnote, .bold) : .ui(.subheadline, .semibold))
                        .textCase(Theme.legendCaps ? .uppercase : nil)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: height)
                        .foregroundStyle(segmentText(on))
                        .background { segment(on) }
                        .offset(y: p.look == .keys && on ? 2 : 0)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(p.look == .keys ? 0 : 2)
        .background {
            if p.look != .keys {
                RoundedRectangle(cornerRadius: Theme.radius + 2).fill(p.wood3.opacity(0.7))
                    .overlay(RoundedRectangle(cornerRadius: Theme.radius + 2).stroke(p.grain.opacity(0.8), lineWidth: 1))
            }
        }
        .animation(.easeOut(duration: 0.12), value: selection)
    }

    private func segmentText(_ on: Bool) -> Color {
        let p = Theme.current
        if p.look == .keys { return on ? p.brassHi : p.ivory }
        return on ? p.onAccent : p.ivory
    }

    @ViewBuilder
    private func segment(_ on: Bool) -> some View {
        let p = Theme.current
        switch p.look {
        case .keys:
            KeyFace(face: p.keyFace, pressed: on)
                .overlay(alignment: .top) {
                    // A lamp over the latched key.
                    Capsule().fill(on ? p.brass : p.grain.opacity(0.4)).frame(width: 14, height: 3).padding(.top, 4)
                        .shadow(color: on ? p.brass : .clear, radius: 3)
                }
        case .plain, .glow:
            RoundedRectangle(cornerRadius: Theme.radius).fill(on ? p.brass : .clear)
                .shadow(color: p.look == .glow && on ? p.brass.opacity(0.7) : .clear, radius: 8)
        }
    }
}

/// One of a few choices, as words: the chosen one bold and bright, the others dim. `size`
/// scales as `style` does.
struct WordChoice<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String
    let size: CGFloat
    let style: Font.TextStyle

    var body: some View {
        HStack(spacing: 20) {
            ForEach(options, id: \.self) { option in
                let on = option == selection
                Button { selection = option } label: {
                    Text(label(option))
                        .font(.ui(size: size, relativeTo: style, on ? .bold : .medium))
                        .foregroundStyle(on ? Theme.ivory : Theme.dim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.quiet)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityShowsLargeContentViewer { Text(label(option)) }
            }
        }
        .animation(.easeOut(duration: 0.12), value: selection)
    }
}

/// A button with no face of its own: it dims while held.
struct QuietButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(!enabled ? 0.4 : configuration.isPressed ? 0.6 : 1)
    }
}

extension ButtonStyle where Self == QuietButtonStyle {
    static var quiet: QuietButtonStyle { QuietButtonStyle() }
}

/// Acts on tap, and repeats while held.
struct RepeatButton: View {
    let systemName: String
    let label: String
    var height: CGFloat = 72
    let action: () -> Void
    @State private var timer: Timer?
    @State private var pressed = false

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 32, weight: .regular))
            .foregroundStyle(Theme.ivory)
            .opacity(pressed ? 0.6 : 1)
            .frame(width: 72, height: height)
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
            .onLongPressGesture(minimumDuration: 0.35, pressing: { pressing in
                pressed = pressing
                if !pressing { stopRepeating() }
            }, perform: {
                timer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { _ in
                    Task { @MainActor in action() }
                }
            })
            .onDisappear(perform: stopRepeating)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
    }

    private func stopRepeating() {
        timer?.invalidate()
        timer = nil
    }
}

/// A slider: a thin track and a marker on it.
/// A touch moves it straight to the finger and drags from there; a double tap goes `home`.
struct Fader: View {
    let value: Double
    let range: ClosedRange<Double>
    var step = 0.01
    var home: Double?
    let onChange: (Double) -> Void

    private let marker = CGSize(width: 6, height: 28)

    var body: some View {
        GeometryReader { geo in
            let length = geo.size.width - marker.width
            let to = length * CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
            ZStack(alignment: .leading) {
                Rectangle().fill(Theme.dim.opacity(0.6)).frame(height: 2)
                Capsule().fill(Theme.ivory).frame(width: marker.width, height: marker.height).offset(x: to)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let f = Double(min(max((drag.location.x - marker.width / 2) / max(1, length), 0), 1))
                let raw = range.lowerBound + f * (range.upperBound - range.lowerBound)
                let snapped = min(max((raw / step).rounded() * step, range.lowerBound), range.upperBound)
                if abs(snapped - value) > step / 2 { onChange(snapped) }
            })
            .simultaneousGesture(TapGesture(count: 2).onEnded { if let home { onChange(home) } })
        }
        .frame(height: 44)
        .accessibilityElement()
        .accessibilityValue(String(format: "%.0f", value))
        .accessibilityAdjustableAction { direction in
            let delta = (range.upperBound - range.lowerBound) / 20
            let next = direction == .increment ? value + delta : value - delta
            onChange(min(max(next, range.lowerBound), range.upperBound))
        }
    }
}

/// The TG12345's quadrant fader window (themes.css): seen from above, a strip whose top
/// curves along the travel, dark at both ends and lit across the crown, with the scale's
/// marks evenly spaced around the arc, so they crowd toward the ends.
private struct QuadrantWindow: View {
    var body: some View {
        let crown = LinearGradient(stops: [
            .init(color: .black, location: 0), .init(color: Color(hex: 0x121212), location: 0.18),
            .init(color: Color(hex: 0x262626), location: 0.42), .init(color: Color(hex: 0x3A3A3A), location: 0.5),
            .init(color: Color(hex: 0x262626), location: 0.58), .init(color: Color(hex: 0x121212), location: 0.82),
            .init(color: .black, location: 1)], startPoint: .leading, endPoint: .trailing)
        let shine = LinearGradient(stops: [
            .init(color: .clear, location: 0.44), .init(color: .white.opacity(0.22), location: 0.5),
            .init(color: .clear, location: 0.56)], startPoint: .leading, endPoint: .trailing)
        let shape = RoundedRectangle(cornerRadius: 2)
        Canvas { context, size in
            var ticks = Path()
            let span = 55.0 * .pi / 180, count = 21
            for i in 0..<count {
                let at = size.width * CGFloat(0.5 + 0.5 * sin(-span + 2 * span * Double(i) / Double(count - 1)) / sin(span))
                let depth = size.height * 0.45
                ticks.addRect(CGRect(x: min(at, size.width - 1), y: (size.height - depth) / 2, width: 1, height: depth))
            }
            context.fill(ticks, with: .color(.white.opacity(0.5)))
            var rails = Path()
            rails.addRect(CGRect(x: 0, y: 0, width: size.width, height: 1))
            rails.addRect(CGRect(x: 0, y: size.height - 1, width: size.width, height: 1))
            context.fill(rails, with: .color(.white.opacity(0.12)))
        }
        .background(crown)
        .overlay(shine)
        .clipShape(shape)
        .overlay(shape.stroke(Color(hex: 0x0A0B0C), lineWidth: 1))
        .shadow(color: .black.opacity(0.65), radius: 4, y: 4)
    }
}

/// A switch in the theme: a track with a knob, or on the hardware themes a latching key with
/// a lamp that lights while it's on.
struct KeyToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        let p = Theme.current
        let on = configuration.isOn
        HStack {
            configuration.label
            Spacer()
            Button { configuration.isOn.toggle() } label: {
                switch p.look {
                case .keys:
                    Text(on ? "On" : "Off").font(.ui(.caption, .heavy)).textCase(.uppercase)
                        .foregroundStyle(p.ivory)
                        .frame(width: 58, height: 34)
                        .background(KeyFace(face: p.keyFace, pressed: on))
                        .overlay(alignment: .leading) {
                            Circle().fill(on ? p.brass : p.grain.opacity(0.5)).frame(width: 7, height: 7).padding(.leading, 7)
                                .shadow(color: on ? p.brass : .clear, radius: 4)
                        }
                        .offset(y: on ? 2 : 0)
                case .plain, .glow:
                    Capsule().fill(on ? p.brass : p.wood3)
                        .overlay(Capsule().stroke(p.grain.opacity(on ? 0 : 0.9), lineWidth: 1))
                        .frame(width: 52, height: 32)
                        .overlay(alignment: on ? .trailing : .leading) {
                            Circle().fill(on ? p.onAccent.opacity(p.look == .glow ? 1 : 0.85) : p.ivory).frame(width: 26, height: 26).padding(3)
                        }
                        .shadow(color: p.look == .glow && on ? p.brass.opacity(0.7) : .clear, radius: 8)
                }
            }
            .buttonStyle(.plain)
            .animation(.easeOut(duration: 0.15), value: on)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(on ? "On" : "Off")
        .accessibilityAction { configuration.isOn.toggle() }
    }
}

/// A control's name: silkscreened capitals on the hardware themes.
struct Legend: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(Theme.legendCaps ? .ui(.footnote, .bold) : .ui(.body))
            .textCase(Theme.legendCaps ? .uppercase : nil)
            .tracking(Theme.legendCaps ? 1.2 : 0)
            .foregroundStyle(Theme.legendCaps ? Theme.dim : Theme.ivory)
    }
}

/// The swing amount beside its fader: blank when straight, else how far toward triplets
/// ("62%"), set like the Swing legend (silkscreened capitals on the hardware themes). It keeps
/// its width when blank, so the fader doesn't change length as the amount appears.
struct SwingAmount: View {
    let swing: Double

    var body: some View {
        Text(swing < 0.505 ? "" : "\(Int((swing * 100).rounded()))%")
            .font(Theme.legendCaps ? .ui(.footnote, .bold) : .ui(.body))
            .textCase(Theme.legendCaps ? .uppercase : nil)
            .tracking(Theme.legendCaps ? 1.2 : 0)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .frame(minWidth: 52, alignment: .trailing)
    }
}

/// A number readout: Synthwave's glowing cyan Orbitron, the TG12345's white VU-meter face,
/// else the theme's title face.
struct Readout: View {
    let text: String
    let size: CGFloat

    var body: some View {
        switch Theme.id {
        case .synthwave:
            Text(text).font(.custom("Orbitron-Bold", size: size * 0.78)).monospacedDigit()
                .foregroundStyle(Color(hex: 0x2DE2E6))
                .shadow(color: Color(hex: 0x2DE2E6).opacity(0.6), radius: size / 10)
        case .tg12345:
            Text(text).font(.custom("GillSans-SemiBold", size: size * 0.8)).monospacedDigit()
                .foregroundStyle(Color(hex: 0x141414))
                .padding(.horizontal, size * 0.18).padding(.vertical, size * 0.02)
                .background(RoundedRectangle(cornerRadius: size * 0.12).fill(
                    LinearGradient(colors: [Color(hex: 0xFAFAF7), Color(hex: 0xEBECE7), Color(hex: 0xD6D7D1)],
                                   startPoint: .top, endPoint: .bottom)))
                .overlay(RoundedRectangle(cornerRadius: size * 0.12).stroke(Color(hex: 0x0C0D0E), lineWidth: max(2, size / 24)))
        default:
            Text(text).font(Theme.title(size)).monospacedDigit().foregroundStyle(Theme.ivory)
        }
    }
}

extension View {
    /// A Form or List on the theme's background, its rows on the theme's panels.
    func themedList() -> some View {
        scrollContentBackground(.hidden)
            .background(ThemedBackground())
    }

    /// A Form or List section's rows on the theme's panel.
    func themedRows() -> some View {
        listRowBackground(Theme.look == .keys ? Theme.wood3.opacity(0.85) : Theme.wood3.opacity(0.6))
    }
}
