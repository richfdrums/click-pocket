import SwiftUI

/// The plain click: its meter, the beats (tap one to change its accent), the subdivision and
/// swing, the gap click, and a slider for big moves in tempo. It scrolls where it doesn't fit,
/// unless the whole frame already does (`frameScrolls`).
struct BasicClickView: View {
    @Environment(AppModel.self) private var model
    let frameScrolls: Bool
    @State private var showMeter = false

    var body: some View {
        Group {
            if frameScrolls {
                content
            } else {
                ScrollView { content }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicatorsFlash(onAppear: true)
            }
        }
        .sheet(isPresented: $showMeter) { MeterSheet().presentationDetents([.medium, .large]) }
    }

    private var content: some View {
        VStack(spacing: 16) {
            Button { showMeter = true } label: { MeterLabel(click: model.click) }
                .buttonStyle(.key)
                .accessibilityLabel("Time signature \(model.click.meter)")
                .frame(maxWidth: .infinity, alignment: .leading)
            BeatRow()
            SubdivisionControl()
            GapControl()
            Fader(value: Double(model.bpm),
                  range: Double(AppModel.tempoRange.lowerBound)...Double(AppModel.tempoRange.upperBound), step: 1) {
                model.setTempo(Int($0.rounded()))
            }
            .accessibilityLabel("Tempo")
            .accessibilityValue("\(model.bpm) BPM")
        }
        .padding(.horizontal, FrameMetrics.margin)
    }
}

private struct MeterLabel: View {
    let click: BasicClick

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(click.meter.description).font(Theme.title(28)).monospacedDigit()
            if click.meter.isGrouped && click.meter.groupings.count > 1 {
                Text(click.grouping.map(String.init).joined(separator: "+")).font(.ui(.caption)).opacity(0.7)
            }
        }
        .frame(minHeight: 44)
    }
}

/// One dot per pulse, spaced by group in /8 meters. Tap a dot to step it through accent,
/// normal, ghost and mute; the one playing lights up.
struct BeatRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let click = model.click
        TimelineView(.animation(paused: !model.isPlaying)) { _ in
            // Nothing lights during a gap click's silent bars.
            let now = model.isPlaying ? model.currentPosition().flatMap { $0.silent ? nil : Int($0.pulse) } : nil
            HStack(spacing: 0) {
                ForEach(0..<click.meter.beats, id: \.self) { pulse in
                    if pulse > 0 && click.meter.isGrouped && click.groupStarts.contains(pulse) {
                        Color.clear.frame(width: 10)
                    }
                    BeatDot(level: click.levels[pulse], lit: now == pulse)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .contentShape(Rectangle())
                        .onTapGesture { model.update { $0.cycleLevel(at: pulse) } }
                        .accessibilityElement()
                        .accessibilityLabel("Beat \(pulse + 1), \(click.levels[pulse].rawValue)")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { model.update { $0.cycleLevel(at: pulse) } }
                }
            }
        }
    }
}

private struct BeatDot: View {
    let level: BeatLevel
    let lit: Bool

    var body: some View {
        let size: CGFloat = switch level {
        case .accent: 34
        case .normal: 26
        case .ghost, .mute: 18
        }
        ZStack {
            if level == .mute {
                Circle().strokeBorder(Theme.dim, style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
            } else if Theme.look == .keys {
                // A lamp: lit in the accent, or dark glass.
                Circle().fill(fill).overlay(Circle().stroke(Theme.current.keyEdge, lineWidth: 1.5))
            } else {
                Circle().fill(fill)
            }
        }
        .frame(width: size, height: size)
        .scaleEffect(lit ? 1.3 : 1)
        .shadow(color: lit ? Theme.playhead : .clear, radius: Theme.look == .glow ? 14 : 8)
        .animation(.easeOut(duration: 0.08), value: lit)
    }

    private var fill: Color {
        let on = Theme.current.light ? Theme.brassHi : .white
        switch level {
        case .accent: return lit ? Theme.playhead.mixed(with: on, 0.5) : Theme.brass
        case .normal: return lit ? on : Theme.ivory.opacity(0.75)
        case .ghost: return lit ? on.opacity(0.8) : Theme.ivory.opacity(0.3)
        case .mute: return .clear
        }
    }
}

/// Subdivision choices for the meter, and the swing slider when the subdivision can swing.
struct SubdivisionControl: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let click = model.click
        let options = Subdivision.options(for: click.meter)
        VStack(spacing: 16) {
            if options.count > 1 {
                KeySegmented(selection: Binding(get: { click.subdivision }, set: { s in model.update { $0.setSubdivision(s) } }),
                             options: options, label: { $0.label(in: click.meter) })
                    .accessibilityLabel("Subdivision")
            }
            if click.subdivision.swings {
                HStack {
                    Legend("Swing")
                        .padding(.trailing, 12)
                    Fader(value: click.swing, range: BasicClick.swingRange, home: BasicClick.swingRange.lowerBound) { v in
                        model.update { $0.swing = v }
                    }
                    .accessibilityLabel("Swing")
                    SwingAmount(swing: click.swing)
                }
            }
        }
    }
}
