import SwiftUI

/// The pattern as a grid: a row per pad, a column per step, one bar at a time. Tap a step to
/// go empty → hard → medium → soft → empty; tap a pad's name for its sound and volume. The
/// step playing is outlined.
struct StepGrid: View {
    @Environment(AppModel.self) private var model
    @State private var bar = 0
    @State private var editingPad: Int?

    static let labelWidth: CGFloat = 58
    static let rowHeight: CGFloat = 34

    var body: some View {
        let groove = model.groove
        let perBar = groove.stepsPerBar
        let shownBar = min(bar, groove.bars - 1)
        VStack(spacing: 8) {
            if groove.bars > 1 {
                Picker("Bar", selection: $bar) {
                    ForEach(0..<groove.bars, id: \.self) { Text("Bar \($0 + 1)").tag($0) }
                }
                .pickerStyle(.segmented)
            }
            GeometryReader { geo in
                let cell = max(14, (geo.size.width - Self.labelWidth) / CGFloat(perBar))
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(0..<Groove.padCount, id: \.self) { pad in
                            HStack(spacing: 0) {
                                Button { editingPad = pad } label: {
                                    Text(groove.pads[pad].sound.shortName).font(.caption.bold()).lineLimit(1)
                                        .frame(width: Self.labelWidth - 4, height: Self.rowHeight, alignment: .leading)
                                }
                                .foregroundStyle(.primary)
                                .padding(.trailing, 4)
                                .accessibilityLabel("\(groove.pads[pad].sound.name) pad settings")
                                ForEach(0..<perBar, id: \.self) { s in
                                    let step = shownBar * perBar + s
                                    StepCell(velocity: groove.hit(pad: pad, step: step),
                                             beatStart: s % groove.stepsPerPulse == 0)
                                        .frame(width: cell, height: Self.rowHeight)
                                        .contentShape(Rectangle())
                                        .onTapGesture { model.updateGroove { $0.cycle(pad: pad, step: step) } }
                                        .accessibilityElement()
                                        .accessibilityLabel("\(groove.pads[pad].sound.name), step \(s + 1)")
                                        .accessibilityValue(groove.hit(pad: pad, step: step).map { "\($0)" } ?? "empty")
                                        .accessibilityAddTraits(.isButton)
                                        .accessibilityAction { model.updateGroove { $0.cycle(pad: pad, step: step) } }
                                }
                            }
                        }
                    }
                    .overlay(alignment: .topLeading) { Playhead(bar: shownBar, cell: cell) }
                }
            }
            .frame(height: CGFloat(Groove.padCount) * (Self.rowHeight + 4))
        }
        .sheet(item: Binding(get: { editingPad.map(PadRef.init) }, set: { editingPad = $0?.id })) { ref in
            PadSheet(pad: ref.id).presentationDetents([.medium])
        }
    }
}

struct PadRef: Identifiable { let id: Int }

/// Outlines the column playing, when it's in the bar shown.
private struct Playhead: View {
    @Environment(AppModel.self) private var model
    let bar: Int
    let cell: CGFloat

    var body: some View {
        TimelineView(.animation(paused: !model.isPlaying)) { _ in
            let groove = model.groove
            if let at = model.currentPosition(), !at.silent, ((at.bar % groove.bars) + groove.bars) % groove.bars == bar {
                let step = min(Int(at.pulse * Double(groove.stepsPerPulse)), groove.stepsPerBar - 1)
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .frame(width: cell, height: CGFloat(Groove.padCount) * (StepGrid.rowHeight + 4) - 4)
                    .offset(x: StepGrid.labelWidth + CGFloat(step) * cell)
                    .allowsHitTesting(false)
            }
        }
    }
}

private struct StepCell: View {
    let velocity: Groove.Velocity?
    let beatStart: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(velocity == nil ? Color.primary.opacity(beatStart ? 0.14 : 0.07) : Color.accentColor.opacity(opacity))
            .padding(1.5)
    }

    private var opacity: Double {
        switch velocity {
        case .hard: return 1
        case .medium: return 0.65
        case .soft: return 0.35
        case nil: return 0
        }
    }
}

/// A pad's sound and volume, and clearing its row.
struct PadSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let pad: Int

    var body: some View {
        let p = model.groove.pads[pad]
        NavigationStack {
            Form {
                SoundPicker(selection: Binding(get: { p.sound }, set: { s in model.updateGroove { $0.pads[pad].sound = s } }))
                HStack {
                    Image(systemName: "speaker.fill").foregroundStyle(.secondary)
                    Slider(value: Binding(get: { p.volume }, set: { v in model.updateGroove { $0.pads[pad].volume = v } }), in: 0...1)
                        .accessibilityLabel("Volume")
                    Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
                }
                Button("Clear this row", role: .destructive) { model.updateGroove { $0.clear(pad: pad) } }
            }
            .navigationTitle("Pad \(pad + 1)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

/// Every sound, drums first, then the click sounds.
struct SoundPicker: View {
    @Binding var selection: SoundID

    var body: some View {
        Picker("Sound", selection: $selection) {
            Section("Drums") { ForEach(SoundID.drums) { Text($0.name).tag($0) } }
            Section("Click sounds") { ForEach(SoundID.clickSounds) { Text($0.name).tag($0) } }
        }
    }
}
