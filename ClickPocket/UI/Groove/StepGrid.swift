import SwiftUI
import UniformTypeIdentifiers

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
                KeySegmented(selection: $bar, options: Array(0..<groove.bars), label: { "Bar \($0 + 1)" }, height: 30)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Bar shown")
            }
            GeometryReader { geo in
                let cell = max(14, (geo.size.width - Self.labelWidth) / CGFloat(perBar))
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(0..<Groove.padCount, id: \.self) { pad in
                            HStack(spacing: 0) {
                                Button { editingPad = pad } label: {
                                    Text(groove.pads[pad].sound.shortName)
                                        .font(Theme.legendCaps ? .ui(.caption2, .heavy) : .ui(.caption, .bold))
                                        .textCase(Theme.legendCaps ? .uppercase : nil)
                                        .lineLimit(1).minimumScaleFactor(0.75)
                                        .frame(width: Self.labelWidth - 4, height: Self.rowHeight, alignment: .leading)
                                }
                                .foregroundStyle(Theme.ivory)
                                .padding(.trailing, 4)
                                .accessibilityLabel("\(groove.pads[pad].sound.name) pad settings")
                                ForEach(0..<perBar, id: \.self) { s in
                                    let step = shownBar * perBar + s
                                    StepCell(velocity: groove.hit(pad: pad, step: step),
                                             beatStart: s % groove.stepsPerPulse == 0, color: Theme.pad(pad))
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
                    .strokeBorder(Theme.playhead, lineWidth: 2)
                    .shadow(color: Theme.look == .glow ? Theme.playhead : .clear, radius: 6)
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
    /// The pad's colour, which a hit fills with.
    let color: Color

    var body: some View {
        Group {
            if Theme.look == .keys {
                // A small key, lit in the accent by how hard the hit is.
                KeyFace(face: velocity == nil ? Theme.current.keyFace.mixed(with: .black, beatStart ? 0 : 0.06)
                                              : Theme.current.keyFace.mixed(with: color, opacity),
                        pressed: velocity != nil, corner: 3)
            } else {
                RoundedRectangle(cornerRadius: 4)
                    .fill(velocity == nil ? Theme.ivory.opacity(beatStart ? 0.14 : 0.07) : color.opacity(opacity))
                    .shadow(color: Theme.look == .glow && velocity != nil ? color.opacity(0.8 * opacity) : .clear, radius: 5)
            }
        }
        .padding(Theme.look == .keys ? 2 : 1.5)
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
                Section {
                SoundPicker(selection: Binding(get: { p.sound }, set: { s in model.updateGroove { $0.pads[pad].sound = s } }))
                HStack {
                    Image(systemName: "speaker.fill").foregroundStyle(Theme.dim)
                    Fader(value: p.volume, range: 0...1) { v in model.updateGroove { $0.pads[pad].volume = v } }
                        .accessibilityLabel("Volume")
                    Image(systemName: "speaker.wave.3.fill").foregroundStyle(Theme.dim)
                }
                Button("Clear this row", role: .destructive) { model.updateGroove { $0.clear(pad: pad) } }
                    .foregroundStyle(Theme.danger)
                }
                .themedRows()
            }
            .themedList()
            .navigationTitle("Pad \(pad + 1)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

/// The sound in use, opening the list of every sound to choose another.
struct SoundPicker: View {
    @Binding var selection: SoundID

    var body: some View {
        NavigationLink {
            SoundList(selection: $selection)
        } label: {
            LabeledContent("Sound", value: selection.name)
        }
    }
}

/// Every sound: the kit, percussion, the electronic kit, the click sounds, then the user's own
/// samples by folder. Tapping one chooses it and plays it.
struct SoundList: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: SoundID
    @State private var importing = false
    @State private var imported: String?

    var body: some View {
        let mine = Dictionary(grouping: model.samples.sounds, by: \.folder)
        List {
            Section {
                Button("Import samples…", systemImage: "square.and.arrow.down") { importing = true }
                    .foregroundStyle(Theme.brassHi)
            } footer: {
                Text("Tap a sound to hear it. Import audio files or whole folders (a pack). You can also copy them into ClickPocket › Samples in the Files app, under On My iPhone.")
                    .foregroundStyle(Theme.dim)
            }
            .themedRows()
            ForEach(mine.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }, id: \.self) { folder in
                Section(folder.isEmpty ? "My samples" : "My samples · \(folder)") {
                    ForEach(mine[folder] ?? []) { row($0) }
                        .onDelete { offsets in
                            for i in offsets { if let s = mine[folder]?[i] { model.samples.delete(s.id) } }
                        }
                }
                .themedRows()
            }
            ForEach([SoundInfo.Section.kit, .percussion, .electronic, .click], id: \.self) { section in
                Section(section.title) {
                    ForEach(SoundCatalog.sounds(in: section)) { row($0) }
                }
                .themedRows()
            }
        }
        .themedList()
        .navigationTitle("Sound")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { model.samples.refresh() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio, .folder], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            let r = model.samples.importItems(urls)
            var text = r.added == 1 ? "Added 1 sample." : "Added \(r.added) samples."
            if !r.skipped.isEmpty { text += " Skipped (not audio, or unreadable): " + r.skipped.prefix(5).joined(separator: ", ") + (r.skipped.count > 5 ? "…" : "") }
            imported = text
        }
        .alert("Import", isPresented: Binding(get: { imported != nil }, set: { if !$0 { imported = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(imported ?? "")
        }
    }

    private func row(_ info: SoundInfo) -> some View {
        Button {
            selection = info.id
            model.preview(info.id)
        } label: {
            HStack {
                Text(info.name).foregroundStyle(Theme.ivory)
                Spacer()
                if info.id == selection { Image(systemName: "checkmark").foregroundStyle(Theme.brassHi) }
            }
        }
        .accessibilityAddTraits(info.id == selection ? .isSelected : [])
    }
}
