import SwiftUI

/// A song on its way in: its tempo, time signature and feel, and (when its drums were
/// transcribed) the bar to make the groove from, the commonest picked to start with. Bars
/// are listed by section, each with a preview; identical bars say how many there are.
/// Import saves it as a preset and switches to it.
struct ImportGrooveView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    let drums: DrumImport
    let onDone: () -> Void
    @State private var bar: Int?
    @State private var twoBars = false

    init(drums: DrumImport, onDone: @escaping () -> Void) {
        self.drums = drums
        self.onDone = onDone
        _bar = State(initialValue: drums.suggested)
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(drums.song.title).font(.ui(.headline))
                    Text("\(drums.bpm) BPM · \(drums.meter.description)" + (drums.hasDrums ? " · \(drums.feel.label)" : ""))
                        .font(.ui(.subheadline)).foregroundStyle(Theme.dim)
                }
                if drums.hasDrums {
                    Toggle("Two bars", isOn: $twoBars)
                        // Ivory would hide its knob.
                        .tint(Theme.dim)
                    if let bar {
                        GroovePreview(groove: drums.groove(bar: bar, twoBars: twoBars))
                            .frame(height: 64)
                            .padding(.vertical, 4)
                    }
                }
            } footer: {
                SectionFooter(drums.hasDrums
                     ? "The groove uses the bar picked below\(twoBars ? " and the one after it" : ""). The bar most like the rest of the song is picked to start with."
                     : "This song's drums haven't been transcribed in Stem Studio, so this makes a click in its tempo and time signature.")
            }
            .themedRows()

            ForEach(sections, id: \.first!.id) { run in
                Section {
                    ForEach(run) { b in row(b) }
                } header: {
                    SectionHeader(run.first?.section ?? "Bars")
                }
                .themedRows()
            }
        }
        .themedList()
        .navigationTitle("Import")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                SheetButton("Import") {
                    model.addImported(named: drums.song.title, setup: drums.setup(bar: bar, twoBars: twoBars))
                    onDone()
                }
            }
        }
    }

    /// Bars in runs of the same section.
    private var sections: [[DrumImport.Bar]] {
        var runs: [[DrumImport.Bar]] = []
        for b in drums.bars {
            if let last = runs.last?.last, last.section == b.section { runs[runs.count - 1].append(b) } else { runs.append([b]) }
        }
        return runs
    }

    private func row(_ b: DrumImport.Bar) -> some View {
        let selected = b.id == bar || (twoBars && bar.map { $0 + 1 == b.id && drums.canPair($0) } == true)
        return Button {
            bar = b.id
        } label: {
            SheetRow(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bar \(b.id + 1)").foregroundStyle(Theme.ivory)
                    Text(!b.usable ? "\(b.beats) beat\(b.beats == 1 ? "" : "s"): not \(drums.meter.description)"
                         : b.hits.isEmpty ? "No drums"
                         : b.alike > 0 ? "Like \(b.alike) other\(b.alike == 1 ? "" : "s")" : "Unlike the others")
                        .font(.ui(.caption)).foregroundStyle(Theme.dim)
                }
                .frame(width: textSize.isAccessibilitySize ? nil : 104, alignment: .leading)
                HStack(spacing: 12) {
                    GroovePreview(groove: drums.groove(bar: b.id, twoBars: false))
                        .frame(height: 34)
                        .opacity(b.usable ? 1 : 0.35)
                    Image(systemName: "checkmark").foregroundStyle(Theme.ivory).opacity(selected ? 1 : 0)
                }
            }
            .contentShape(Rectangle())
        }
        .disabled(!b.usable || b.hits.isEmpty)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A groove in miniature, drawn as the step grid is: a row per pad that plays, and a mark per
/// hit in the pad's tint, as tall as it's hard.
struct GroovePreview: View {
    let groove: Groove

    var body: some View {
        Canvas { context, size in
            let rows = (0..<Groove.padCount).filter { pad in (0..<groove.stepCount).contains { groove.hit(pad: pad, step: $0) != nil } }
            guard !rows.isEmpty else { return }
            let w = size.width / CGFloat(groove.stepCount), h = size.height / CGFloat(rows.count)
            func mark(_ step: Int, _ row: Int, _ size: CGSize, _ color: Color) {
                let rect = CGRect(x: (CGFloat(step) + 0.5) * w - size.width / 2, y: (CGFloat(row) + 0.5) * h - size.height / 2,
                                  width: size.width, height: size.height)
                context.fill(Path(roundedRect: rect, cornerRadius: min(size.width, size.height) / 2), with: .color(color))
            }
            for (r, pad) in rows.enumerated() {
                for step in 0..<groove.stepCount {
                    if let v = groove.hit(pad: pad, step: step) {
                        let tall: CGFloat = v == .hard ? 0.9 : v == .medium ? 0.55 : 0.25
                        mark(step, r, CGSize(width: min(12, w * 0.68, max(3, h * 0.4)), height: max(1.5, h * tall)), Theme.hit(pad))
                    } else if step % groove.stepsPerPulse == 0 {
                        mark(step, r, CGSize(width: 2, height: 2), Theme.dim.opacity(0.85))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A DrumImport to navigate to.
struct PendingImport: Identifiable, Hashable {
    let id = UUID()
    let drums: DrumImport
    static func == (a: PendingImport, b: PendingImport) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
