import SwiftUI

/// The pads, to play live: a block of six, three across, each tinted with its own colour from
/// the theme (the step grid's rows use the same ones). iPhones don't sense pressure, so how
/// hard a hit is comes from where the pad is touched: near the top is hard, the middle medium,
/// near the bottom soft, as the marks on it show. With Record on while playing, hits are
/// written into the pattern on the nearest step.
struct PadGrid: View {
    @Environment(AppModel.self) private var model

    static let gap: CGFloat = 3
    private static let columns = 3

    /// As tall as the step grid, or with large text as short as this: each strength is then
    /// still 33 points of the pad.
    static let leastHeight: CGFloat = 200
    /// How far a name may shrink at the largest text, so that it stays whole.
    static let nameScale: CGFloat = 0.6

    var body: some View {
        VStack(spacing: Self.gap) {
            ForEach(Array(stride(from: 0, to: Groove.padCount, by: Self.columns)), id: \.self) { first in
                HStack(spacing: Self.gap) {
                    ForEach(first..<(first + Self.columns), id: \.self) { pad in
                        PadButton(name: model.groove.pads[pad].sound.shortName, color: Theme.pad(pad)) { velocity in
                            model.hitPad(pad, velocity: velocity)
                        }
                    }
                }
            }
        }
        .frame(minHeight: Self.leastHeight, maxHeight: StepLayout.height)
        .clipShape(RoundedRectangle(cornerRadius: 22))
    }

    /// How hard a hit is, `y` down a pad `height` tall.
    static func velocity(at y: CGFloat, height: CGFloat) -> Groove.Velocity {
        let third = height / 3
        return y < third ? .hard : y < 2 * third ? .medium : .soft
    }
}

private struct PadButton: View {
    let name: String
    let color: Color
    let hit: (Groove.Velocity) -> Void
    @State private var down = false
    @State private var hits = 0

    var body: some View {
        GeometryReader { geo in
            face(LinearGradient(colors: [Theme.ground.mixed(with: color, 0.34), Theme.ground.mixed(with: color, 0.14)],
                                startPoint: .top, endPoint: .bottom), ink: Theme.ivory)
                // Hit, it shows its full colour, which fades.
                .keyframeAnimator(initialValue: 0.0, trigger: hits) { pad, flash in
                    pad.overlay { face(color, ink: Theme.ground).opacity(flash) }
                } keyframes: { _ in
                    MoveKeyframe(1)
                    LinearKeyframe(0, duration: 0.3, timingCurve: .easeOut)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                    guard !down else { return }
                    down = true
                    hit(PadGrid.velocity(at: g.startLocation.y, height: geo.size.height))
                    hits += 1
                }.onEnded { _ in down = false })
        }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { hit(.medium) }
        .accessibilityShowsLargeContentViewer { Text(name) }
    }

    /// The pad, its name, and a mark in the middle of each third, longer where a hit is harder.
    private func face(_ fill: some ShapeStyle, ink: Color) -> some View {
        Rectangle().fill(fill)
            .overlay(alignment: .bottomLeading) {
                Text(name).font(.ui(size: 18, relativeTo: .headline, .semibold))
                    .lineLimit(1).minimumScaleFactor(PadGrid.nameScale)
                    .padding(.leading, 13).padding(.trailing, 23).padding(.bottom, 11)
            }
            .overlay(alignment: .trailing) {
                VStack(spacing: 0) {
                    ForEach([CGFloat(22), 14, 6], id: \.self) { length in
                        Capsule().frame(width: 6, height: length).frame(maxHeight: .infinity)
                    }
                }
                .opacity(0.6)
                .padding(.trailing, 13)
            }
            .foregroundStyle(ink)
    }
}
