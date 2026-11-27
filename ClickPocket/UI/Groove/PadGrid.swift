import SwiftUI

/// The 8 pads, to play live. iPhones don't sense pressure, so how hard a hit is comes from
/// where the pad is touched: near the top is hard, the middle medium, near the bottom soft.
/// With Record on while playing, hits are written into the pattern on the nearest step.
struct PadGrid: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(0..<Groove.padCount, id: \.self) { pad in
                PadButton(name: model.groove.pads[pad].sound.name) { velocity in
                    model.hitPad(pad, velocity: velocity)
                }
            }
        }
    }
}

private struct PadButton: View {
    let name: String
    let hit: (Groove.Velocity) -> Void
    @State private var down = false
    @State private var flash = 0.0

    var body: some View {
        GeometryReader { geo in
            face
                .overlay(alignment: .topLeading) {
                    Text(name).font(Theme.legendCaps ? .caption2.weight(.heavy) : .caption.bold())
                        .textCase(Theme.legendCaps ? .uppercase : nil)
                        .foregroundStyle(Theme.ivory)
                        .padding(8)
                }
                .overlay(alignment: .trailing) {
                    VStack { Text("hard"); Spacer(); Text("soft") }
                        .font(.caption2).foregroundStyle(Theme.dim).padding(6)
                }
                .offset(y: Theme.look == .keys && down ? 2 : 0)
                .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                    guard !down else { return }
                    down = true
                    hit(Self.velocity(at: g.startLocation.y, height: geo.size.height))
                    flash = 1
                    withAnimation(.easeOut(duration: 0.25)) { flash = 0 }
                }.onEnded { _ in down = false })
        }
        .frame(height: 64)
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { hit(.medium) }
    }

    /// Flashes in the accent when hit: a rounded pad (glowing for Synthwave), or a hardware
    /// key that sinks while held.
    @ViewBuilder
    private var face: some View {
        let p = Theme.current
        switch p.look {
        case .keys:
            KeyFace(face: p.keyFace.mixed(with: p.brass, 0.85 * flash), pressed: down)
        case .plain, .glow:
            RoundedRectangle(cornerRadius: 12)
                .fill(p.wood3.mixed(with: p.brass, 0.15 + 0.7 * flash))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(p.grain.opacity(0.8), lineWidth: 1))
                .shadow(color: p.look == .glow ? p.brass.opacity(0.9 * flash) : .clear, radius: 12)
        }
    }

    static func velocity(at y: CGFloat, height: CGFloat) -> Groove.Velocity {
        let third = height / 3
        return y < third ? .hard : y < 2 * third ? .medium : .soft
    }
}
