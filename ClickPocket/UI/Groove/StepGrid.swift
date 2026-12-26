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
    var openedPad: () -> Void = {}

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
                                .hiddenUnderKitPanel()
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
        return Button {
            openedPad()
            editingPad = pad
        } label: {
            Text(sound.shortName)
                .font(.ui(size: 14, relativeTo: .footnote, .semibold))
                .lineLimit(1).minimumScaleFactor(StepLayout.nameScale)
                .foregroundStyle(Theme.ivory)
                .padding(.trailing, 3)
                .frame(width: StepLayout.nameWidth, height: StepLayout.rowHeight, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.quiet)
        .accessibilityLabel("\(sound.name) pad settings".spoken)
        .accessibilityShowsLargeContentViewer { Text(sound.shortName) }
        .hiddenUnderKitPanel()
    }

    private func step(_ s: Int, of pad: Int, in groove: Groove, _ layout: StepLayout) -> some View {
        let step = bar * groove.stepsPerBar + s
        let velocity = groove.hit(pad: pad, step: step)
        return StepMark(velocity: velocity, onBeat: s % groove.stepsPerPulse == 0, layout: layout,
                        color: Theme.hit(pad))
            .contentShape(Rectangle())
            .onTapGesture { model.updateGroove { $0.cycle(pad: pad, step: step) } }
            .accessibilityElement()
            .accessibilityLabel("\(groove.pads[pad].sound.name), step \(s + 1)".spoken)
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
            if let now = model.playingStep(), now.bar == bar {
                PlayingColumn(now: now, groove: model.groove, layout: layout)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The column of the step playing `now`.
struct PlayingColumn: View {
    let now: (bar: Int, step: Int)
    let groove: Groove
    let layout: StepLayout

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<Groove.padCount, id: \.self) { pad in
                StepMark(velocity: groove.hit(pad: pad, step: now.bar * groove.stepsPerBar + now.step), onBeat: true, live: true, layout: layout, color: Theme.live)
            }
        }
        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.live.opacity(0.22)))
        .offset(x: CGFloat(now.step) * layout.cell)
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
            List {
                Section {
                    SoundPicker(selection: Binding(get: { p.sound }, set: { s in model.updateGroove { $0.pads[pad].sound = s } }),
                                kit: model.groove.kit)
                    VolumeRow(label: "Volume", volume: p.volume) { v in model.updateGroove { $0.pads[pad].volume = v } }
                    Button("Clear this row", role: .destructive) { model.updateGroove { $0.clear(pad: pad) } }
                        .foregroundStyle(Theme.danger)
                }
                .themedRows()
            }
            .themedList()
            .navigationTitle("Pad \(pad + 1)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { SheetButton("Done") { dismiss() } }
            }
        }
    }
}

/// The sound in use, opening the list of every sound to choose another.
struct SoundPicker: View {
    @Binding var selection: SoundID
    /// The kit whose drums the list offers, and what it says under them.
    let kit: DrumKit
    var kitFooter: String?

    var body: some View {
        NavigationLink {
            SoundList(selection: $selection, kit: kit, kitFooter: kitFooter)
        } label: {
            LabeledContent("Sound", value: selection.name)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Sound")
                .accessibilityValue(selection.name.spoken)
        }
    }
}

/// The sounds to choose from: the user's own samples by folder, the kit's drums, percussion and
/// the click sounds, then who recorded them. Tapping one chooses it and plays it.
struct SoundList: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: SoundID
    let kit: DrumKit
    let kitFooter: String?
    /// The old electronic sound in use when the list opened, which stays listed to go back to.
    @State private var old: SoundID?
    @State private var importing = false
    @State private var imported: String?

    init(selection: Binding<SoundID>, kit: DrumKit, kitFooter: String?) {
        _selection = selection
        self.kit = kit
        self.kitFooter = kitFooter
        _old = State(initialValue: selection.wrappedValue.isOldElectronic ? selection.wrappedValue : nil)
    }

    var body: some View {
        let mine = Dictionary(grouping: model.samples.sounds, by: \.folder)
        List {
            Section {
                Button("Import samples…", systemImage: "square.and.arrow.down") { importing = true }
                    .foregroundStyle(Theme.ivory)
            } footer: {
                SectionFooter("Tap a sound to hear it. Import audio files or whole folders (a pack). You can also copy them into ClickPocket › Samples in the Files app, under On My iPhone.")
            }
            .themedRows()
            ForEach(mine.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }, id: \.self) { folder in
                Section {
                    ForEach(mine[folder] ?? []) { row($0) }
                        .onDelete { offsets in
                            for i in offsets { if let s = mine[folder]?[i] { model.samples.delete(s.id) } }
                        }
                } header: {
                    SectionHeader(folder.isEmpty ? "My samples" : "My samples · \(folder)")
                }
                .themedRows()
            }
            if let info = old?.info {
                Section {
                    row(info)
                } header: {
                    SectionHeader("Old electronic sound")
                } footer: {
                    SectionFooter("The 808 kit replaced these. This one keeps playing until you choose another.")
                        .accessibilityLabel("The 808 kit replaced these. This one keeps playing until you choose another.".spoken)
                }
                .themedRows()
            }
            section("\(kit.name) kit", .kit, footer: kitFooter)
            section(SoundInfo.Section.percussion.title, .percussion)
            section(SoundInfo.Section.click.title, .click)
            Section {
                NavigationLink("Sound credits") { SoundCredits() }
                    .foregroundStyle(Theme.ivory)
            }
            .themedRows()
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

    private func section(_ title: String, _ section: SoundInfo.Section, footer: String? = nil) -> some View {
        Section {
            ForEach(SoundCatalog.sounds(in: section)) { row($0) }
        } header: {
            SectionHeader(title).accessibilityLabel(title.spoken)
        } footer: {
            if let footer { SectionFooter(footer) }
        }
        .themedRows()
    }

    private func row(_ info: SoundInfo) -> some View {
        Button {
            selection = info.id
            model.preview(info.id)
        } label: {
            HStack {
                Text(info.name).foregroundStyle(Theme.ivory)
                Spacer()
                if info.id == selection { Image(systemName: "checkmark").foregroundStyle(Theme.ivory) }
            }
        }
        .accessibilityLabel(info.name.spoken)
        .accessibilityAddTraits(info.id == selection ? .isSelected : [])
    }
}
