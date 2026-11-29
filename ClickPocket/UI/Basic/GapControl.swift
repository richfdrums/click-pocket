import SwiftUI

/// The gap click: on or off, and when on, how many bars play and how many are silent. The bar
/// counts keep their place while it's off (hidden), so turning it on or off moves nothing.
struct GapControl: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let gap = model.gap
        VStack(spacing: 8) {
            Toggle(isOn: Binding(get: { gap.isOn }, set: { on in change { $0.isOn = on } })) { Legend("Gap click") }
                .toggleStyle(KeyToggleStyle())
            HStack(spacing: 6) {
                Text("Play")
                bars(gap.playBars, label: "Bars played") { n in change { $0.playBars = n } }
                Text(gap.playBars == 1 ? "bar, mute" : "bars, mute")
                bars(gap.muteBars, label: "Bars muted") { n in change { $0.muteBars = n } }
                Text(gap.muteBars == 1 ? "bar" : "bars")
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.dim)
            .opacity(gap.isOn ? 1 : 0)
            .disabled(!gap.isOn)
            .accessibilityHidden(!gap.isOn)
        }
    }

    private func change(_ edit: (inout Gap) -> Void) {
        var g = model.gap
        edit(&g)
        model.setGap(g)
    }

    private func bars(_ value: Int, label: String, set: @escaping (Int) -> Void) -> some View {
        Menu {
            Picker(label, selection: Binding(get: { value }, set: set)) {
                ForEach(Gap.barRange, id: \.self) { Text("\($0)").tag($0) }
            }
        } label: {
            Text("\(value)").monospacedDigit().bold().frame(minWidth: 36, minHeight: 32)
                .foregroundStyle(KeyBackground.text())
                .background(KeyBackground())
        }
        .accessibilityLabel(label)
        .accessibilityValue("\(value)")
    }
}
