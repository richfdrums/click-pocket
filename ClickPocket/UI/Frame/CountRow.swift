import SwiftUI

/// The count in one line, "1 & 2 &", with the step playing big and bright. `gapsBefore` are
/// beats with extra room before them, where a group starts. Where the steps would be too narrow
/// to read, only the beats show.
struct CountRow: View {
    @Environment(AppModel.self) private var model
    let beats: Int
    let stepsPerBeat: Int
    let swing: Double
    var gapsBefore: Set<Int> = []
    /// Whether it heads the step grid's columns: a beat's number is over its first step, even
    /// where only the beats show.
    var overSteps = false
    let compact: Bool

    var body: some View {
        GeometryReader { geo in
            let gaps = CGFloat(gapsBefore.count)
            // Two-digit beats in many groups would run together at full size.
            let tight = beats >= 10 && (geo.size.width - 12 * gaps) / CGFloat(beats) < 21
            let gap: CGFloat = tight ? 8 : 12
            let room = geo.size.width - gap * gaps
            let showsSteps = room / CGFloat(beats * stepsPerBeat) >= 16
            let steps = showsSteps ? stepsPerBeat : 1
            let column = room / CGFloat(beats * steps)
            let shift = overSteps && !showsSteps ? (column / CGFloat(stepsPerBeat) - column) / 2 : 0
            TimelineView(.animation(paused: !model.isPlaying)) { _ in
                // Nothing lights during a gap click's silent bars.
                let at = model.isPlaying ? model.currentPosition().flatMap { $0.silent ? nil : $0 } : nil
                let now = at.map { Self.step(at: $0.pulse, stepsPerBeat: steps, swing: swing) }
                HStack(spacing: 0) {
                    ForEach(0..<(beats * steps), id: \.self) { step in
                        let beat = step / steps
                        CountStep(text: step % steps == 0 ? "\(beat + 1)" : Self.syllables(steps)[step % steps - 1],
                                  onBeat: step % steps == 0, lit: step == now, column: column,
                                  beatSize: tight ? 12 : 15, liveSize: compact ? 26 : 30)
                            .offset(x: shift)
                            .padding(.leading, step % steps == 0 && gapsBefore.contains(beat) ? gap : 0)
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .frame(height: Self.height(compact: compact))
        .dynamicTypeSize(.large)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static func height(compact: Bool) -> CGFloat { compact ? 26 : 32 }

    /// What's said between two beats.
    static func syllables(_ stepsPerBeat: Int) -> [String] {
        switch stepsPerBeat {
        case 2: ["&"]
        case 3: ["&", "a"]
        case 4: ["e", "&", "a"]
        default: []
        }
    }

    /// The step sounding `pulse` pulses into the bar: the last one reached, with swing.
    static func step(at pulse: Double, stepsPerBeat: Int, swing: Double) -> Int {
        let beat = Int(pulse), into = pulse - Double(beat)
        let step = (0..<stepsPerBeat).last { Steps.offset($0, of: stepsPerBeat, swing: swing) <= into } ?? 0
        return beat * stepsPerBeat + step
    }
}

private struct CountStep: View {
    let text: String
    let onBeat: Bool
    let lit: Bool
    let column: CGFloat
    let beatSize: CGFloat
    let liveSize: CGFloat

    var body: some View {
        ZStack {
            Text(text)
                .font(.ui(size: onBeat ? beatSize : 13, relativeTo: .body, onBeat ? .semibold : .medium))
                .foregroundStyle(onBeat ? Theme.ivory : Theme.dim)
                .fixedSize()
                .opacity(lit ? 0 : 1)
            // A little wider than its column, but not over its neighbours.
            Text(text)
                .font(.ui(size: liveSize, relativeTo: .body, .bold))
                .foregroundStyle(Theme.live)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: column + 4)
                .opacity(lit ? 1 : 0)
        }
        .monospacedDigit()
        .frame(width: column)
        // It lights at once, so it never reads late, and fades.
        .animation(lit ? nil : .easeOut(duration: 0.12), value: lit)
    }
}
