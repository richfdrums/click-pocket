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
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.accentColor.opacity(0.18 + 0.6 * flash))
                .overlay(alignment: .topLeading) {
                    Text(name).font(.caption.bold()).padding(8)
                }
                .overlay(alignment: .trailing) {
                    VStack { Text("hard"); Spacer(); Text("soft") }
                        .font(.caption2).foregroundStyle(.secondary).padding(6)
                }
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

    static func velocity(at y: CGFloat, height: CGFloat) -> Groove.Velocity {
        let third = height / 3
        return y < third ? .hard : y < 2 * third ? .medium : .soft
    }
}
