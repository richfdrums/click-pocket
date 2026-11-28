import SwiftUI

/// The groove pad: the pattern as a step grid, or 6 pads to play and record live. Meter,
/// resolution, bars and full screen along the top; swing and the gap click under the pattern;
/// tempo, Tap, Record and Play along the bottom.
struct GrooveView: View {
    @Environment(AppModel.self) private var model
    // A `-surface pads` launch argument opens on the pads (for screenshots).
    @State private var view = Surface(rawValue: UserDefaults.standard.string(forKey: "surface")?.capitalized ?? "") ?? .steps
    @State private var showMeter = false
    @State private var showFullScreen = false

    enum Surface: String, CaseIterable, Identifiable {
        case steps = "Steps", pads = "Pads"
        var id: String { rawValue }
    }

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
                Button { showFullScreen = true } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").frame(width: 24, height: 36)
                }
                .buttonStyle(.key)
                .accessibilityLabel("Full screen")
            }
            KeySegmented(selection: $view, options: Surface.allCases, label: \.rawValue)
                .accessibilityLabel("View")
            Group {
                switch view {
                case .steps: StepGrid()
                case .pads: PadGrid()
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            if groove.swings {
                HStack {
                    Legend("Swing")
                    Fader(value: groove.swing, range: BasicClick.swingRange, home: BasicClick.swingRange.lowerBound) { v in
                        model.updateGroove { $0.swing = v }
                    }
                    .accessibilityLabel("Swing")
                    Text(groove.swing < 0.505 ? "Straight" : "\(Int((groove.swing * 100).rounded()))%")
                        .monospacedDigit().lineLimit(1).fixedSize()
                        .frame(minWidth: 72, alignment: .trailing)
                }
            }
            GapControl()
            TransportBar()
        }
        .padding()
        .sheet(isPresented: $showMeter) { MeterSheet().presentationDetents([.medium, .large]) }
        .fullScreenCover(isPresented: $showFullScreen) { FullScreenClickView() }
        .alert("Couldn't play", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.dismissError() } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

/// Tempo (− BPM +), Tap, Record and Play in one row.
struct TransportBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            RepeatButton(systemName: "minus", label: "Slower", size: 36) { model.nudgeTempo(by: -1) }
            VStack(spacing: 2) {
                Readout(text: "\(model.bpm)", size: 26)
                Legend("BPM").font(.ui(.caption2))
            }
            .frame(minWidth: 48)
            .accessibilityElement(children: .combine)
            RepeatButton(systemName: "plus", label: "Faster", size: 36) { model.nudgeTempo(by: 1) }
            Spacer(minLength: 0)
            Button { model.tap() } label: {
                Text("Tap").bold().textCase(Theme.legendCaps ? .uppercase : nil).lineLimit(1).fixedSize().frame(minHeight: 48)
            }
            .buttonStyle(.key)
            Button { model.toggleRecording() } label: {
                Image(systemName: "record.circle").font(.ui(.title2)).frame(minHeight: 48)
            }
            .buttonStyle(KeyButtonStyle(latched: model.isRecording, lit: model.isRecording ? Theme.danger : nil))
            .accessibilityLabel(model.isRecording ? "Recording on" : "Recording off")
            Button { model.togglePlaying() } label: {
                Image(systemName: model.isPlaying ? "stop.fill" : "play.fill").font(.ui(.title2)).frame(minWidth: 48, minHeight: 48)
            }
            .buttonStyle(KeyButtonStyle(primary: true, latched: model.isPlaying))
            .accessibilityLabel(model.isPlaying ? "Stop" : "Play")
        }
    }
}
