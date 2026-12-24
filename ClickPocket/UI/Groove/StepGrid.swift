import SwiftUI
import UniformTypeIdentifiers

/// The pattern as a grid, one bar at a time: a row per pad, a column per step, under the count.
/// Tap a step to go empty → hard → medium → soft → empty; tap a pad's name for its sound and
/// volume. The column playing is lit.
struct StepGrid: View {
    @Environment(AppModel.self) private var model
    @State private var editingPad: Int?
    let bar: Int
    let compact: Bool

    var body: some View {
        let groove = model.groove
        let perBar = groove.stepsPerBar
        GeometryReader { geo in
            let layout = StepLayout(steps: perBar, width: geo.size.width)
            HStack(alignment: .bottom, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(0..<Groove.padCount, id: \.self) { name($0, of: groove) }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(spacing: 0) {
                        CountRow(groove: groove, compact: compact, overSteps: true)
                        VStack(spacing: 0) {
                            ForEach(0..<Groove.padCount, id: \.self) { pad in
                                HStack(spacing: 0) {
                                    ForEach(0..<perBar, id: \.self) { s in
                                        step(s, of: pad, in: groove, layout)
                                    }
                                }
                            }
                        }
                        .overlay(alignment: .topLeading) { Playhead(bar: bar, layout: layout) }
                    }
                    .frame(width: layout.width)
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                // A wider pattern runs off the edge of the screen, so it's clear there's more.
                .contentMargins(.trailing, FrameMetrics.margin, for: .scrollContent)
                .padding(.trailing, -FrameMetrics.margin)
            }
        }
        .frame(height: CountRow.height(compact: compact) + StepLayout.height)
        .sheet(item: Binding(get: { editingPad.map(PadRef.init) }, set: { editingPad = $0?.id })) { ref in
            PadSheet(pad: ref.id).presentationDetents([.medium])
        }
    }

    private func name(_ pad: Int, of groove: Groove) -> some View {
        let sound = groove.pads[pad].sound
        return Button { editingPad = pad } label: {
            Text(sound.shortName)
                .font(.ui(size: 14, relativeTo: .footnote, .semibold))
                .lineLimit(1).minimumScaleFactor(StepLayout.nameScale)
                .foregroundStyle(Theme.ivory)
                .padding(.trailing, 3)
                .frame(width: StepLayout.nameWidth, height: StepLayout.rowHeight, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.quiet)
        .accessibilityLabel("\(sound.name) pad settings")
        .accessibilityShowsLargeContentViewer { Text(sound.shortName) }
    }

    private func step(_ s: Int, of pad: Int, in groove: Groove, _ layout: StepLayout) -> some View {
        let step = bar * groove.stepsPerBar + s
        let velocity = groove.hit(pad: pad, step: step)
        return StepMark(velocity: velocity, onBeat: s % groove.stepsPerPulse == 0, layout: layout,
                        color: Theme.pad(pad).mixed(with: Theme.ivory, 0.45))
            .contentShape(Rectangle())
            .onTapGesture { model.updateGroove { $0.cycle(pad: pad, step: step) } }
            .accessibilityElement()
            .accessibilityLabel("\(groove.pads[pad].sound.name), step \(s + 1)")
            .accessibilityValue(velocity.map { "\($0)" } ?? "empty")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.updateGroove { $0.cycle(pad: pad, step: step) } }
    }
}

struct PadRef: Identifiable { let id: Int }

/// Lights the column playing, when it's in the bar shown: a wash, with bigger marks over the
/// ones there.
private struct Playhead: View {
    @Environment(AppModel.self) private var model
    let bar: Int
    let layout: StepLayout

    var body: some View {
        TimelineView(.animation(paused: !model.isPlaying)) { _ in
            let groove = model.groove
            if let now = model.playingStep(), now.bar == bar {
                VStack(spacing: 0) {
                    ForEach(0..<Groove.padCount, id: \.self) { pad in
                        StepMark(velocity: groove.hit(pad: pad, step: bar * groove.stepsPerBar + now.step),
                                 onBeat: true, live: true, layout: layout, color: Theme.live)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 6).fill(Theme.live.opacity(0.22)))
                .offset(x: CGFloat(now.step) * layout.cell)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A step: a mark as tall as the hit is hard, or a dot when it's empty.
private struct StepMark: View {
    let velocity: Groove.Velocity?
    let onBeat: Bool
    var live = false
    let layout: StepLayout
    let color: Color

    var body: some View {
        Group {
            if let velocity {
                let size = layout.hit(velocity, live: live)
                RoundedRectangle(cornerRadius: 6).fill(color).frame(width: size.width, height: size.height)
            } else {
                let size = StepLayout.dot(onBeat: onBeat, live: live)
                Circle().fill(live ? color : Theme.dim.opacity(onBeat ? 0.85 : 0.55)).frame(width: size, height: size)
            }
        }
        .frame(width: layout.cell, height: StepLayout.rowHeight)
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
