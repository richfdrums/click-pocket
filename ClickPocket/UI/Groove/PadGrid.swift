import SwiftUI

/// The pads, to play live: big coloured squares, three across, each in its own colour from the
/// theme (the step grid's rows use the same ones). iPhones don't sense pressure, so how hard a
/// hit is comes from where the pad is touched: near the top is hard, the middle medium, near
/// the bottom soft. With Record on while playing, hits are written into the pattern on the
/// nearest step.
struct PadGrid: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(0..<Groove.padCount, id: \.self) { pad in
                PadButton(name: model.groove.pads[pad].sound.shortName, color: Theme.pad(pad)) { velocity in
                    model.hitPad(pad, velocity: velocity)
                }
                .aspectRatio(1, contentMode: .fit)
            }
        }
        .padding(.top, 4)
    }
}

private struct PadButton: View {
    let name: String
    let color: Color
    let hit: (Groove.Velocity) -> Void
    @State private var down = false
    @State private var flash = 0.0

    var body: some View {
        GeometryReader { geo in
            face
                .overlay(alignment: .bottomLeading) {
                    Text(name).font(Theme.legendCaps ? .ui(.caption, .heavy) : .ui(.subheadline, .bold))
                        .textCase(Theme.legendCaps ? .uppercase : nil)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(Theme.current.onPad)
                        .padding(10)
                }
                .overlay(alignment: .topTrailing) {
                    VStack(alignment: .trailing) { Text("hard"); Spacer(); Text("soft") }
                        .font(.ui(.caption2, .semibold))
                        .foregroundStyle(Theme.current.onPad.opacity(0.55))
                        .padding(.horizontal, 8).padding(.vertical, 6)
                }
                .scaleEffect(down && Theme.look != .keys ? 0.96 : 1)
                .offset(y: Theme.look == .keys && down ? 2 : 0)
                .animation(.easeOut(duration: 0.08), value: down)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                    guard !down else { return }
                    down = true
                    hit(Self.velocity(at: g.startLocation.y, height: geo.size.height))
                    flash = 1
                    withAnimation(.easeOut(duration: 0.3)) { flash = 0 }
                }.onEnded { _ in down = false })
        }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { hit(.medium) }
    }

    /// The pad's colour, flashing lighter when hit: a rounded square (glowing for Synthwave),
    /// or a hardware key that sinks while held.
    @ViewBuilder
    private var face: some View {
        let lit = color.mixed(with: .white, 0.5 * flash)
        switch Theme.look {
        case .keys:
            KeyFace(face: lit, pressed: down, corner: 8)
        case .plain, .glow:
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [lit.mixed(with: .white, 0.12), lit, lit.mixed(with: .black, 0.12)],
                                     startPoint: .top, endPoint: .bottom))
                .shadow(color: Theme.look == .glow ? color.opacity(0.35 + 0.6 * flash) : .black.opacity(0.3),
                        radius: Theme.look == .glow ? 8 + 10 * flash : 4, y: Theme.look == .glow ? 0 : 3)
        }
    }

    static func velocity(at y: CGFloat, height: CGFloat) -> Groove.Velocity {
        let third = height / 3
        return y < third ? .hard : y < 2 * third ? .medium : .soft
    }
}
