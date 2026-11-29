import SwiftUI

/// A song on its way in: its tempo, time signature and feel, and (when its drums were
/// transcribed) the bar to make the groove from, the commonest picked to start with. Bars
/// are listed by section, each with a preview; identical bars say how many there are.
/// Import saves it as a preset and switches to it.
struct ImportGrooveView: View {
    @Environment(AppModel.self) private var model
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
                    Toggle(isOn: $twoBars) { Legend("Two bars") }
                        .toggleStyle(KeyToggleStyle())
                    if let bar {
                        GroovePreview(groove: drums.groove(bar: bar, twoBars: twoBars))
                            .frame(height: 64)
                            .padding(.vertical, 4)
                    }
                }
            } footer: {
                Text(drums.hasDrums
                     ? "The groove uses the bar picked below\(twoBars ? " and the one after it" : ""). The bar most like the rest of the song is picked to start with."
                     : "This song's drums haven't been transcribed in Stem Studio, so this makes a click in its tempo and time signature.")
                    .foregroundStyle(Theme.dim)
            }
            .themedRows()

            ForEach(sections, id: \.first!.id) { run in
                Section {
                    ForEach(run) { b in row(b) }
                } header: {
                    Text(run.first?.section ?? "Bars").foregroundStyle(Theme.dim)
                }
                .themedRows()
            }
        }
        .themedList()
        .navigationTitle("Import")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Import") {
                    model.addImported(named: drums.song.title, setup: drums.setup(bar: bar, twoBars: twoBars))
                    onDone()
                }
                .bold()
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
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bar \(b.id + 1)").foregroundStyle(Theme.ivory)
                    Text(!b.usable ? "\(b.beats) beat\(b.beats == 1 ? "" : "s"): not \(drums.meter.description)"
                         : b.hits.isEmpty ? "No drums"
                         : b.alike > 0 ? "Like \(b.alike) other\(b.alike == 1 ? "" : "s")" : "Unlike the others")
                        .font(.ui(.caption)).foregroundStyle(Theme.dim)
                }
                .frame(width: 104, alignment: .leading)
                GroovePreview(groove: drums.groove(bar: b.id, twoBars: false))
                    .frame(height: 34)
                    .opacity(b.usable ? 1 : 0.35)
                Image(systemName: "checkmark").foregroundStyle(Theme.brassHi).opacity(selected ? 1 : 0)
            }
            .contentShape(Rectangle())
        }
        .disabled(!b.usable || b.hits.isEmpty)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A groove in miniature: a row per pad that plays, a cell per step, lit in the pad's colour.
struct GroovePreview: View {
    let groove: Groove

    var body: some View {
        Canvas { context, size in
            let rows = (0..<Groove.padCount).filter { pad in (0..<groove.stepCount).contains { groove.hit(pad: pad, step: $0) != nil } }
            guard !rows.isEmpty else { return }
            let w = size.width / CGFloat(groove.stepCount), h = size.height / CGFloat(rows.count)
            for (r, pad) in rows.enumerated() {
                for step in 0..<groove.stepCount {
                    let rect = CGRect(x: CGFloat(step) * w + 0.5, y: CGFloat(r) * h + 0.5, width: max(1, w - 1), height: max(1, h - 1))
                    let path = Path(roundedRect: rect, cornerRadius: min(2, w / 4))
                    if let v = groove.hit(pad: pad, step: step) {
                        let alpha = v == .hard ? 1 : v == .medium ? 0.65 : 0.35
                        context.fill(path, with: .color(Theme.pad(pad).opacity(alpha)))
                    } else {
                        context.fill(path, with: .color(Theme.ivory.opacity(step % groove.stepsPerPulse == 0 ? 0.12 : 0.06)))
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
