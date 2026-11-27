import SwiftUI

/// The groove pad: the pattern as a step grid, or 8 pads to play and record live. Meter,
/// resolution, bars and full screen along the top; swing and the gap click under the pattern;
/// tempo, Tap, Record and Play along the bottom.
struct GrooveView: View {
    @Environment(AppModel.self) private var model
    @State private var view = Surface.steps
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
                    Text(groove.meter.description).font(.title2.bold()).monospacedDigit().frame(minHeight: 36)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Time signature \(groove.meter)")
                Menu {
                    Picker("Resolution", selection: Binding(get: { groove.stepsPerPulse },
                                                            set: { s in model.updateGroove { $0.setResolution(s) } })) {
                        ForEach(Groove.resolutions(for: groove.meter), id: \.self) {
                            Text(Groove.resolutionLabel($0, in: groove.meter)).tag($0)
                        }
                    }
                } label: {
                    Text(Groove.resolutionLabel(groove.stepsPerPulse, in: groove.meter)).frame(minHeight: 36)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Resolution")
                Picker("Bars", selection: Binding(get: { groove.bars }, set: { b in model.updateGroove { $0.setBars(b) } })) {
                    ForEach(Groove.barChoices, id: \.self) { Text($0 == 1 ? "1 bar" : "\($0) bars").tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 140)
                Spacer(minLength: 0)
                Button { showFullScreen = true } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").frame(width: 36, height: 36)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Full screen")
            }
            Picker("View", selection: $view) {
                ForEach(Surface.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Group {
                switch view {
                case .steps: StepGrid()
                case .pads: PadGrid()
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            if groove.swings {
                HStack {
                    Text("Swing")
                    Slider(value: Binding(get: { groove.swing }, set: { v in model.updateGroove { $0.swing = v } }),
                           in: BasicClick.swingRange)
                        .accessibilityLabel("Swing")
                    Text(groove.swing < 0.505 ? "Straight" : "\(Int((groove.swing * 100).rounded()))%")
                        .monospacedDigit().frame(width: 72, alignment: .trailing)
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
            VStack(spacing: 0) {
                Text("\(model.bpm)").font(.title2.bold()).monospacedDigit()
                Text("BPM").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(minWidth: 48)
            .accessibilityElement(children: .combine)
            RepeatButton(systemName: "plus", label: "Faster", size: 36) { model.nudgeTempo(by: 1) }
            Spacer(minLength: 0)
            Button { model.tap() } label: { Text("Tap").bold().lineLimit(1).fixedSize().frame(minHeight: 48) }
                .buttonStyle(.bordered)
            Button { model.toggleRecording() } label: {
                Image(systemName: "record.circle").font(.title2).frame(minHeight: 48)
            }
            .buttonStyle(.bordered)
            .tint(model.isRecording ? .red : .secondary)
            .accessibilityLabel(model.isRecording ? "Recording on" : "Recording off")
            Button { model.togglePlaying() } label: {
                Image(systemName: model.isPlaying ? "stop.fill" : "play.fill").font(.title2).frame(minWidth: 48, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel(model.isPlaying ? "Stop" : "Play")
        }
    }
}
