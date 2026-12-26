import SwiftUI

/// The tempo with − and +, then Tap, Play, and the mode's own button: the click's sounds, or
/// Record for the groove. Both modes share this one, at the bottom within thumb reach.
struct Transport: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let metrics: FrameMetrics
    let showSounds: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            tempo
            HStack(spacing: 6) {
                Button { model.tap() } label: {
                    Text("Tap").modifier(SideLabel())
                }
                .buttonStyle(.quiet)
                play
                switch model.mode {
                case .click: sounds
                case .groove: record
                }
            }
            .frame(height: metrics.playSize)
            .padding(.horizontal, 8)
            .padding(.top, metrics.lowerGap)
        }
        .padding(.top, metrics.upperGap)
        .padding(.bottom, metrics.bottomInset)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var tempo: some View {
        VStack(spacing: metrics.unitGap) {
            HStack(spacing: 0) {
                RepeatButton(systemName: "minus", label: "Slower", height: metrics.nudgeHeight) { model.nudgeTempo(by: -1) }
                Text("\(model.bpm)")
                    .font(Theme.numeral(.tempo, metrics.numeralSize)).monospacedDigit()
                    .tracking(-0.045 * metrics.numeralSize)
                    .contentTransition(reduceMotion ? .identity : .numericText(value: Double(model.bpm)))
                    // Its line is taller than the row, which would otherwise shrink it. What hangs
                    // over the middle mustn't take its touches.
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .allowsHitTesting(false)
                RepeatButton(systemName: "plus", label: "Faster", height: metrics.nudgeHeight) { model.nudgeTempo(by: 1) }
            }
            .frame(height: metrics.numeralHeight)
            .padding(.horizontal, 12)
            Text(Self.unitLabel(model.meter))
                .font(metrics.compact ? .ui(size: 13, relativeTo: .footnote, .medium) : .ui(size: 15, relativeTo: .subheadline, .medium))
                .foregroundStyle(Theme.dim)
                .frame(height: metrics.unitHeight)
                .padding(.horizontal, FrameMetrics.margin)
        }
    }

    private var play: some View {
        Button { model.togglePlaying() } label: {
            Image(systemName: model.isPlaying ? "stop.fill" : "play.fill")
                .font(.system(size: metrics.playSize * 0.4))
                // Animating the swap has the first Play after an install compile shaders, which
                // holds up the screen past beat 1.
                .transaction { $0.animation = nil }
                // A triangle looks centred a little right of its middle.
                .offset(x: model.isPlaying ? 0 : metrics.playSize * 0.025)
                .foregroundStyle(Theme.onLive)
                .frame(width: metrics.playSize, height: metrics.playSize)
                .background(Circle().fill(Theme.live))
                .contentShape(Circle())
        }
        .buttonStyle(.quiet)
        .accessibilityLabel(model.isPlaying ? "Stop" : "Play")
    }

    private var sounds: some View {
        let voices = model.click.voicesInUse
        return Button(action: showSounds) {
            VStack(spacing: 0) {
                Text("Sounds")
                Text(voices.map(\.voice.sound.shortName).joined(separator: ", "))
                    .font(.ui(size: 13, relativeTo: .footnote, .medium)).foregroundStyle(Theme.dim)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .modifier(SideLabel())
        }
        .buttonStyle(.quiet)
        .accessibilityLabel("Sounds")
        .accessibilityValue(voices.map { "\($0.name) \($0.voice.sound.name.spoken)" }.joined(separator: ", "))
    }

    private var record: some View {
        let on = model.isRecording
        return Button { model.toggleRecording() } label: {
            HStack(spacing: 8) {
                Circle().strokeBorder(lineWidth: on ? 8 : 2).frame(width: 16, height: 16)
                Text(on ? "Recording" : "Record")
            }
            .foregroundStyle(on ? Theme.danger : Theme.ivory)
            .modifier(SideLabel())
        }
        .buttonStyle(.quiet)
        .accessibilityLabel(on ? "Recording on" : "Recording off")
    }

    /// BPM counts the meter's pulse, so say which note that is when it isn't the quarter.
    static func unitLabel(_ meter: Meter) -> String {
        switch meter.unit {
        case 2: return "BPM, counting half notes"
        case 8: return "BPM, counting 8th notes"
        case 16: return "BPM, counting 16th notes"
        default: return "BPM"
        }
    }
}

/// A label beside Play: it fills the space, so all of it can be tapped.
private struct SideLabel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.ui(size: 20, relativeTo: .title3, .semibold))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
    }
}

private extension BasicClick {
    /// The voices that sound, with their names for VoiceOver.
    var voicesInUse: [(name: String, voice: ClickVoice)] {
        [("Accent", accent), ("beat", beat)] + (subdivision == .none ? [] : [("subdivision", subdivisionVoice)])
    }
}
