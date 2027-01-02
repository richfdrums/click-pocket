import SwiftUI

/// The count: a big number per pulse, its size showing how hard it's played, with what's said
/// between the beats under it and a beam under each group. Tap a beat to step it through
/// accent, normal, ghost and mute; the one playing lights up.
struct BeatCount: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let click = model.click
        let syllables = CountRow.syllables(click.subdivision.stepsPerPulse).joined(separator: " ")
        GeometryReader { geo in
            let layout = BeatLayout(meter: click.meter, grouping: click.grouping, levels: click.levels, subdivided: !syllables.isEmpty,
                                    in: geo.size, width: Self.width)
            TimelineView(.animation(paused: !model.isPlaying)) { _ in
                // Nothing lights during a gap click's silent bars.
                let now = model.isPlaying ? model.currentPosition().flatMap { $0.silent ? nil : Int($0.pulse) } : nil
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(layout.rows, id: \.first) { row in
                        HStack(spacing: layout.gap) {
                            ForEach(row, id: \.self) { group in
                                HStack(spacing: 0) {
                                    ForEach(group, id: \.self) { pulse in
                                        beat(pulse, of: click, syllables: syllables, lit: now == pulse, in: layout)
                                    }
                                }
                                .background(alignment: .top) { beam(layout) }
                            }
                        }
                    }
                }
                .padding(.horizontal, layout.margin)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
    }

    /// How wide a beat's number is at size 1.
    static func width(_ number: Int, _ level: BeatLevel) -> CGFloat {
        Theme.numeralWidth(number, level == .accent ? .accent : .beat) + (number >= 10 ? BeatLayout.tracking : 0)
    }

    private func beat(_ pulse: Int, of click: BasicClick, syllables: String, lit: Bool, in layout: BeatLayout) -> some View {
        BeatCell(number: pulse + 1, level: click.levels[pulse], syllables: syllables, lit: lit, layout: layout)
            .contentShape(Rectangle())
            .onTapGesture { model.update { $0.cycleLevel(at: pulse) } }
            .accessibilityElement()
            .accessibilityLabel("Beat \(pulse + 1), \(click.levels[pulse].rawValue)")
            .accessibilityValue("of \(click.meter.beats)")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.update { $0.cycleLevel(at: pulse) } }
    }

    /// A hairline under a group, along the middle of where the lit beam goes.
    private func beam(_ layout: BeatLayout) -> some View {
        Capsule().fill(Theme.dim.opacity(0.45)).frame(height: 2)
            .padding(.horizontal, 4)
            .offset(y: layout.beamTop + (BeatLayout.beamHeight - 2) / 2)
    }
}

/// One beat: its number standing on the row's baseline, or a bar when it's muted.
struct BeatCell: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let number: Int
    let level: BeatLevel
    let syllables: String
    let lit: Bool
    let layout: BeatLayout

    var body: some View {
        Color.clear
            .overlay(alignment: .top) { mark }
            // It grows from the line it stands on.
            .scaleEffect(lit && !reduceMotion ? BeatLayout.litScale : 1,
                         anchor: UnitPoint(x: 0.5, y: layout.baseline / max(1, layout.rowHeight)))
            .overlay(alignment: .top) {
                if let size = layout.syllable {
                    Text(syllables)
                        .font(.custom(Theme.family, fixedSize: size).weight(.medium))
                        .foregroundStyle(Theme.dim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 2)
                        .frame(height: size * 1.25)
                        .offset(y: layout.baseline + 8)
                }
            }
            .overlay(alignment: .top) {
                Capsule().fill(Theme.live).frame(height: BeatLayout.beamHeight)
                    .padding(.horizontal, 4)
                    .offset(y: layout.beamTop)
                    .opacity(lit ? 1 : 0)
            }
            .frame(width: layout.cell, height: layout.rowHeight)
            // It lights at once, so it never reads late, and fades.
            .animation(lit ? nil : .easeOut(duration: 0.12), value: lit)
    }

    @ViewBuilder
    private var mark: some View {
        let size = layout.size(of: level)
        switch level {
        case .accent: numeral(.accent, size, Theme.ivory)
        case .normal: numeral(.beat, size, Theme.ivory)
        case .ghost: numeral(.beat, size, Theme.dim)
        case .mute:
            let height = max(4, size * 0.09)
            Capsule().fill(lit ? Theme.live : Theme.dim)
                .frame(width: max(12, size * 0.36), height: height)
                .offset(y: layout.baseline - height)
        }
    }

    private func numeral(_ kind: Theme.Numeral, _ size: CGFloat, _ color: Color) -> some View {
        Text("\(number)")
            .font(Theme.numeral(kind, size)).monospacedDigit()
            .tracking(number >= 10 ? BeatLayout.tracking * size : 0)
            .foregroundStyle(lit ? Theme.live : color)
            // The layout has made it fit. Its line is taller than the room over the baseline.
            .fixedSize()
            .alignmentGuide(.bottom) { $0[.firstTextBaseline] }
            .frame(height: layout.baseline, alignment: .bottom)
    }
}
