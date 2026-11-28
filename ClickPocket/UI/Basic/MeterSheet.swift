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
                            Button { model.setMeter(m) } label: {
                                Text(m.description).font(.ui(.headline)).monospacedDigit().frame(maxWidth: .infinity, minHeight: 30)
                            }
                            .buttonStyle(KeyButtonStyle(primary: m == meter, latched: m == meter))
                            .accessibilityAddTraits(m == meter ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 6)
                }
                .themedRows()
                Section("Time signature") {
                    Stepper(value: Binding(get: { meter.beats }, set: { b in model.setMeter(Meter(b, meter.unit)) }),
                            in: Meter.beatRange) {
                        Text("\(meter.beats) per bar").monospacedDigit()
                    }
                    KeySegmented(selection: Binding(get: { meter.unit }, set: { u in model.setMeter(Meter(meter.beats, u)) }),
                                 options: Meter.units, label: { "1/\($0)" }, height: 32)
                        .accessibilityLabel("Note")
                }
                .themedRows()
                if model.mode == .click && meter.groupings.count > 1 {
                    Section("Grouping") {
                        ForEach(meter.groupings, id: \.self) { g in
                            Button {
                                model.update { $0.setGrouping(g) }
                            } label: {
                                HStack {
                                    Text(g.map(String.init).joined(separator: " + ")).monospacedDigit()
                                    Spacer()
                                    if g == click.grouping { Image(systemName: "checkmark").foregroundStyle(Theme.brassHi) }
                                }
                            }
                            .foregroundStyle(Theme.ivory)
                        }
                    }
                    .themedRows()
                }
            }
            .themedList()
            .navigationTitle(meter.description)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
