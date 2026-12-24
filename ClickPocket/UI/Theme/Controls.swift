import SwiftUI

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
                WordButton(text: label(option), on: option == selection, size: size, style: style, alignment: .leading) {
                    selection = option
                }
            }
        }
        .animation(.easeOut(duration: 0.12), value: selection)
    }
}

/// A choice as a word, underlined too when `on` where `underlined`, and lit while it's `live`.
struct WordButton: View {
    let text: String
    let on: Bool
    let size: CGFloat
    let style: Font.TextStyle
    var alignment: Alignment = .center
    var underlined = false
    var live = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.ui(size: size, relativeTo: style, on || live ? .bold : .medium)).monospacedDigit()
                .foregroundStyle(live ? Theme.live : on ? Theme.ivory : Theme.dim)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .overlay(alignment: .bottom) {
                    if underlined && on { Capsule().fill(live ? Theme.live : Theme.ivory).frame(height: 2).offset(y: 4) }
                }
                .frame(minWidth: 44, minHeight: 44, alignment: alignment)
                .contentShape(Rectangle())
        }
        .buttonStyle(.quiet)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Text(text) }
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
    var width: CGFloat = 72
    var height: CGFloat = 72
    var glyph: CGFloat = 32
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @State private var timer: Timer?
    @State private var pressed = false

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: glyph))
            .foregroundStyle(Theme.ivory)
            .opacity(!enabled ? 0.4 : pressed ? 0.6 : 1)
            .frame(width: width, height: height)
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
            // Disabled while held, at the end of a range, it may not hear the finger lift.
            .onChange(of: enabled) { if !enabled { pressed = false; stopRepeating() } }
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

/// A slider: a thin track and a marker on it. A tap moves it to the finger, as does dragging
/// sideways from anywhere on it; a double tap goes `home`. Swiping up or down on it scrolls what
/// it's in, and leaves it alone. `spoken` is its value for VoiceOver.
struct Fader: View {
    let value: Double
    let range: ClosedRange<Double>
    var step = 0.01
    var home: Double?
    var spoken: String?
    let onChange: (Double) -> Void

    @Environment(\.isEnabled) private var enabled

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
            .gesture(SidewaysPan { move(to: $0, length: length) })
            .simultaneousGesture(SpatialTapGesture().onEnded { move(to: $0.location.x, length: length) })
            .simultaneousGesture(TapGesture(count: 2).onEnded { if let home { onChange(home) } })
        }
        .frame(height: 44)
        .accessibilityElement()
        .accessibilityValue(spoken ?? String(format: "%.0f", value))
        .accessibilityAdjustableAction { direction in
            let delta = (range.upperBound - range.lowerBound) / 20
            let next = direction == .increment ? value + delta : value - delta
            onChange(min(max(next, range.lowerBound), range.upperBound))
        }
    }

    private func move(to x: CGFloat, length: CGFloat) {
        guard enabled else { return }
        let f = Double(min(max((x - marker.width / 2) / max(1, length), 0), 1))
        let raw = range.lowerBound + f * (range.upperBound - range.lowerBound)
        let snapped = min(max((raw / step).rounded() * step, range.lowerBound), range.upperBound)
        if abs(snapped - value) > step / 2 { onChange(snapped) }
    }
}

/// A drag that starts sideways, giving where the finger is. One that starts up or down is left
/// to the scroll view around it, which SwiftUI's DragGesture would keep it from.
private struct SidewaysPan: UIGestureRecognizerRepresentable {
    let onMove: (CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        if pan.state == .began || pan.state == .changed { onMove(context.converter.localLocation.x) }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }

        /// Scrolling waits to hear which way the drag goes.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}

/// A sheet's own Done, or what else finishes with it.
struct SheetButton: View {
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) { Text(title).font(.ui(.body, .bold)).foregroundStyle(Theme.ivory) }
    }
}

/// A sound's volume, from 0 to 1.
struct VolumeRow: View {
    let label: String
    let volume: Double
    let onChange: (Double) -> Void

    var body: some View {
        HStack {
            Image(systemName: "speaker.fill").accessibilityHidden(true)
            Fader(value: volume, range: 0...1, spoken: "\(Int((volume * 100).rounded())) percent", onChange: onChange)
                .accessibilityLabel(label)
            Image(systemName: "speaker.wave.3.fill").accessibilityHidden(true)
        }
        .foregroundStyle(Theme.dim)
    }
}

/// The words over a section of a list, and under one.
struct SectionHeader: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.ui(size: 15, relativeTo: .subheadline, .medium)).foregroundStyle(Theme.dim).textCase(nil)
    }
}

struct SectionFooter: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.ui(.footnote)).foregroundStyle(Theme.dim).listRowSeparator(.hidden)
    }
}

/// A row's parts side by side, or one under another at the largest text sizes, where words
/// would break.
struct SheetRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var textSize
    var spacing: CGFloat = 8
    @ViewBuilder let content: Content

    var body: some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                                  : AnyLayout(HStackLayout(spacing: spacing))
        layout { content }
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// A list on the page's colour, its rows with no panels of their own.
    func themedList() -> some View {
        listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.ground.ignoresSafeArea())
    }

    /// A list section's rows: nothing behind them, and a faint line between.
    func themedRows() -> some View {
        listRowBackground(Color.clear)
            .listRowSeparatorTint(Theme.dim.opacity(0.28))
            .listSectionSeparator(.hidden, edges: .top)
    }
}
