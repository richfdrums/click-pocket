import SwiftUI

/// The groove pad: the pattern, with its settings scrolling in the room left under it. The
/// pattern stays out of the scroll view, which would delay hits on the pads.
struct GrooveView: View {
    @Binding var surface: Surface

    enum Surface: String, CaseIterable, Identifiable {
        case steps = "Steps", pads = "Pads"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            GroovePattern(surface: $surface)
            ScrollView { GrooveSettings() }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicatorsFlash(onAppear: true)
        }
    }
}

/// The pattern as a step grid, or 6 pads to play and record live.
struct GroovePattern: View {
    @Binding var surface: GrooveView.Surface

    var body: some View {
        VStack(spacing: 14) {
            KeySegmented(selection: $surface, options: GrooveView.Surface.allCases, label: \.rawValue)
                .accessibilityLabel("View")
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            switch surface {
            case .steps: StepGrid()
            case .pads: PadGrid().dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
        }
        .padding(.horizontal, FrameMetrics.margin)
    }
}

/// The groove's meter, resolution, bars, swing and gap click.
struct GrooveSettings: View {
    @Environment(AppModel.self) private var model
    @State private var showMeter = false

    var body: some View {
        let groove = model.groove
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                Button { showMeter = true } label: {
                    Text(groove.meter.description).font(Theme.title(22)).monospacedDigit().frame(minHeight: 36)
                }
                .buttonStyle(.key)
                .accessibilityLabel("Time signature \(groove.meter)")
                Menu {
                    Picker("Resolution", selection: Binding(get: { groove.stepsPerPulse },
                                                            set: { s in model.updateGroove { $0.setResolution(s) } })) {
                        ForEach(Groove.resolutions(for: groove.meter), id: \.self) {
                            Text(Groove.resolutionLabel($0, in: groove.meter)).tag($0)
                        }
                    }
                } label: {
                    Text(Groove.resolutionLabel(groove.stepsPerPulse, in: groove.meter))
                        .font(.ui(.subheadline, .semibold)).textCase(Theme.legendCaps ? .uppercase : nil)
                        .frame(minHeight: 36)
                        .padding(.horizontal, 12)
                        .foregroundStyle(KeyBackground.text())
                        .background(KeyBackground())
                }
                .accessibilityLabel("Resolution")
                KeySegmented(selection: Binding(get: { groove.bars }, set: { b in model.updateGroove { $0.setBars(b) } }),
                             options: Groove.barChoices, label: { $0 == 1 ? "1 bar" : "\($0) bars" })
                    .frame(maxWidth: 150)
                    .accessibilityLabel("Bars")
                Spacer(minLength: 0)
            }
            if groove.swings {
                HStack {
                    Legend("Swing")
                        .padding(.trailing, 12)
                    Fader(value: groove.swing, range: BasicClick.swingRange, home: BasicClick.swingRange.lowerBound) { v in
                        model.updateGroove { $0.swing = v }
                    }
                    .accessibilityLabel("Swing")
                    SwingAmount(swing: groove.swing)
                }
            }
            GapControl()
        }
        .padding(.top, 8)
        .padding(.horizontal, FrameMetrics.margin)
        .sheet(isPresented: $showMeter) { MeterSheet().presentationDetents([.medium, .large]) }
    }
}
