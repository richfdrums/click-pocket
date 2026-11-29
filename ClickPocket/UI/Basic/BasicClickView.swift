import SwiftUI

/// The plain click: meter and sounds along the top, the tempo, the beats (tap one to change its
/// accent), the subdivision and swing, and Tap and Play at the bottom within thumb reach.
///
/// It must fit the screen: a stack taller than its space is centred on it, which would push
/// the top bar up into the status bar. The spacers share out any room left, and where it
/// still doesn't fit (a small iPhone, large text) it scrolls.
struct BasicClickView: View {
    @Environment(AppModel.self) private var model
    @State private var showMeter = false
    @State private var showSounds = false
    @State private var showFullScreen = false

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .sheet(isPresented: $showMeter) { MeterSheet().presentationDetents([.medium, .large]) }
        .sheet(isPresented: $showSounds) { SoundsSheet().presentationDetents([.medium, .large]) }
        .fullScreenCover(isPresented: $showFullScreen) { FullScreenClickView() }
        .alert("Couldn't play", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.dismissError() } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private var content: some View {
        VStack(spacing: 18) {
            HStack {
                Button { showMeter = true } label: { MeterLabel(click: model.click) }
                    .buttonStyle(.key)
                    .accessibilityLabel("Time signature \(model.click.meter)")
                Spacer()
                Button { showFullScreen = true } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").font(.ui(.title3)).frame(width: 32, height: 44)
                }
                .buttonStyle(.key)
                .accessibilityLabel("Full screen")
                Button { showSounds = true } label: {
                    Image(systemName: "speaker.wave.2.fill").font(.ui(.title3)).frame(width: 32, height: 44)
                }
                .buttonStyle(.key)
                .accessibilityLabel("Sounds")
            }
            Spacer(minLength: 0)
            TempoControl()
            // The beats and the controls below them get more room than the rest.
            VStack(spacing: Self.lowerSpacing) {
                BeatRow()
                SubdivisionControl()
                GapControl()
            }
            Spacer(minLength: 0)
            HStack(spacing: 16) {
                Button { model.tap() } label: {
                    Text("Tap").font(Theme.title(24)).textCase(Theme.legendCaps ? .uppercase : nil)
                        .frame(maxWidth: .infinity, minHeight: 64)
                }
                .buttonStyle(.key)
                Button { model.togglePlaying() } label: {
                    Image(systemName: model.isPlaying ? "stop.fill" : "play.fill")
                        .font(.ui(.largeTitle)).frame(maxWidth: .infinity, minHeight: 64)
                }
                .buttonStyle(KeyButtonStyle(primary: true, latched: model.isPlaying))
                .accessibilityLabel(model.isPlaying ? "Stop" : "Play")
            }
            .padding(.top, Self.lowerSpacing - 18)
        }
        .padding()
    }

    private static let lowerSpacing: CGFloat = 28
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

/// The BPM, − and + (hold to repeat), and a slider for big moves.
struct TempoControl: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 20) {
                RepeatButton(systemName: "minus", label: "Slower") { model.nudgeTempo(by: -1) }
                VStack(spacing: 0) {
                    Readout(text: "\(model.bpm)", size: 88)
                        .contentTransition(.numericText(value: Double(model.bpm)))
                        .frame(minWidth: 180)
                        .padding(.bottom, 4)
                    Legend(unitLabel).font(.ui(.caption))
                }
                RepeatButton(systemName: "plus", label: "Faster") { model.nudgeTempo(by: 1) }
            }
            Fader(value: Double(model.bpm),
                  range: Double(AppModel.tempoRange.lowerBound)...Double(AppModel.tempoRange.upperBound), step: 1) {
                model.setTempo(Int($0.rounded()))
            }
            .accessibilityLabel("Tempo")
        }
    }

    /// BPM counts the meter's pulse, so say which note that is when it isn't the quarter.
    private var unitLabel: String {
        switch model.click.meter.unit {
        case 2: return "BPM · half notes"
        case 8: return "BPM · eighth notes"
        case 16: return "BPM · 16th notes"
        default: return "BPM"
        }
    }
}

/// Acts on tap, and repeats while held.
struct RepeatButton: View {
    let systemName: String
    let label: String
    var size: CGFloat = 56
    let action: () -> Void
    @State private var timer: Timer?
    @State private var pressed = false

    var body: some View {
        Image(systemName: systemName)
            .font(size < 50 ? .ui(.body, .bold) : .ui(.title2, .bold))
            .foregroundStyle(KeyBackground.text(pressed: pressed))
            .frame(width: size, height: size)
            .background(KeyBackground(pressed: pressed, round: true))
            .offset(y: pressed && Theme.look == .keys ? 2 : 0)
            .contentShape(Circle())
            .onTapGesture(perform: action)
            .onLongPressGesture(minimumDuration: 0.35, pressing: { pressing in
                pressed = pressing
                if !pressing { stopRepeating() }
            }, perform: {
                timer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { _ in
                    Task { @MainActor in action() }
                }
            })
            .onDisappear(perform: stopRepeating)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
    }

    private func stopRepeating() {
        timer?.invalidate()
        timer = nil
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
        VStack(spacing: 28) {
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
