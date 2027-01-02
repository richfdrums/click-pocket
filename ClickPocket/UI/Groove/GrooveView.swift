import SwiftUI

/// The groove pad: the pattern as a step grid, or 6 pads to play and record live.
struct GrooveView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    @Binding var surface: Surface
    let compact: Bool
    let openedPad: () -> Void
    /// The bar the step grid shows.
    @State private var bar = 0

    enum Surface: String, CaseIterable, Identifiable {
        case steps = "Steps", pads = "Pads"
        var id: String { rawValue }
    }

    var body: some View {
        let shownBar = min(bar, model.groove.bars - 1)
        // Beside the switch there's only room for the hint at the default size.
        let hintBelow = textSize > .large
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                WordChoice(selection: $surface, options: Surface.allCases, label: \.rawValue, size: 18, style: .headline)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("View")
                Spacer(minLength: 8)
                switch surface {
                case .steps: if model.groove.bars > 1 { BarSwitch(bar: $bar, shown: shownBar) }
                case .pads: if !hintBelow { hint }
                }
            }
            .frame(height: FrameMetrics.rowHeight)
            .hiddenUnderKitPanel()
            switch surface {
            case .steps:
                StepGrid(bar: shownBar, compact: compact, openedPad: openedPad)
            case .pads:
                // The largest text needs the room more: the marks on the pads say the same.
                if hintBelow && !textSize.isAccessibilitySize {
                    hint.fixedSize(horizontal: false, vertical: true).padding(.bottom, 4).hiddenUnderKitPanel()
                }
                CountRow(groove: model.groove, compact: compact)
                PadGrid(hint: textSize.isAccessibilitySize ? Self.padHint : nil)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, FrameMetrics.margin)
    }

    private static let padHint = "Top is hard, bottom is soft"

    private var hint: some View {
        Text(Self.padHint)
            .font(.ui(size: 14, relativeTo: .footnote, .medium))
            .foregroundStyle(Theme.dim)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

/// Which bar the grid shows: that one is bold and underlined, and the one playing is lit.
private struct BarSwitch: View {
    @Environment(AppModel.self) private var model
    @Binding var bar: Int
    let shown: Int

    var body: some View {
        HStack(spacing: 0) {
            Text("Bar")
                .font(.ui(size: 18, relativeTo: .headline, .regular)).foregroundStyle(Theme.dim)
                .accessibilityHidden(true)
            TimelineView(.animation(paused: !model.isPlaying)) { _ in
                let playing = model.playingStep()?.bar
                HStack(spacing: 0) {
                    ForEach(0..<model.groove.bars, id: \.self) { i in
                        WordButton(text: "\(i + 1)", on: i == shown, size: 18, style: .headline, underlined: true,
                                   live: i == playing) { bar = i }
                            .accessibilityLabel("Bar \(i + 1)")
                    }
                }
            }
        }
        // The last number ends at the margin, not its target.
        .padding(.trailing, -14)
        .lineLimit(1)
        .animation(.easeOut(duration: 0.12), value: shown)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Bar shown")
    }
}

extension AppModel {
    /// The bar of the groove playing and the step in it. Nil when stopped, before the first beat
    /// and in a gap click's silent bars.
    func playingStep() -> (bar: Int, step: Int)? {
        guard isPlaying, let at = currentPosition(), !at.silent else { return nil }
        let step = CountRow.step(at: at.pulse, stepsPerBeat: groove.stepsPerPulse, swing: groove.swing)
        return (((at.bar % groove.bars) + groove.bars) % groove.bars, min(step, groove.stepsPerBar - 1))
    }
}

extension CountRow {
    /// A groove's count. `overSteps` puts it over the step grid's columns.
    init(groove: Groove, compact: Bool, overSteps: Bool = false) {
        self.init(beats: groove.meter.beats, stepsPerBeat: groove.stepsPerPulse, swing: groove.swing,
                  overSteps: overSteps, compact: compact)
    }
}
