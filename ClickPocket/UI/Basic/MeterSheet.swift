import SwiftUI

/// Time signature for whichever mode is showing: shortcuts, any N/D, and (for the basic click)
/// the grouping of odd /8 meters.
struct MeterSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let click = model.click
        let meter = model.meter
        NavigationStack {
            Form {
                Section("Common") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 64))], spacing: 8) {
                        ForEach(Meter.common, id: \.self) { m in
                            Button(m.description) { model.setMeter(m) }
                                .buttonStyle(.bordered)
                                .tint(m == meter ? .accentColor : .secondary)
                                .monospacedDigit()
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section("Time signature") {
                    Stepper(value: Binding(get: { meter.beats }, set: { b in model.setMeter(Meter(b, meter.unit)) }),
                            in: Meter.beatRange) {
                        Text("\(meter.beats) per bar").monospacedDigit()
                    }
                    Picker("Note", selection: Binding(get: { meter.unit }, set: { u in model.setMeter(Meter(meter.beats, u)) })) {
                        ForEach(Meter.units, id: \.self) { Text("1/\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                if model.mode == .click && meter.groupings.count > 1 {
                    Section("Grouping") {
                        ForEach(meter.groupings, id: \.self) { g in
                            Button {
                                model.update { $0.setGrouping(g) }
                            } label: {
                                HStack {
                                    Text(g.map(String.init).joined(separator: " + ")).monospacedDigit()
                                    Spacer()
                                    if g == click.grouping { Image(systemName: "checkmark") }
                                }
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                }
            }
            .navigationTitle(meter.description)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
