import SwiftUI

/// The plain click: the beats (tap one to change its accent), and a slider for big moves in
/// tempo.
struct BasicClickView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            BeatRow().frame(minHeight: 150, maxHeight: .infinity)
            Fader(value: Double(model.bpm),
                  range: Double(AppModel.tempoRange.lowerBound)...Double(AppModel.tempoRange.upperBound), step: 1,
                  spoken: "\(model.bpm) BPM") {
                model.setTempo(Int($0.rounded()))
            }
            .accessibilityLabel("Tempo")
        }
        .padding(.horizontal, FrameMetrics.margin)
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
        .aspectRatio(1, contentMode: .fit)
        // Smaller where there isn't room, as with 16 beats in groups.
        .frame(maxWidth: size, maxHeight: size)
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
