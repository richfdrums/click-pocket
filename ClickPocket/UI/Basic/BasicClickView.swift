import SwiftUI

/// The plain click: the count (tap a beat to change its accent), and a slider for big moves in
/// tempo.
struct BasicClickView: View {
    @Environment(AppModel.self) private var model
    /// Whether it's in a scroll view, where the count takes the height it likes best.
    let scrolls: Bool

    var body: some View {
        VStack(spacing: 0) {
            BeatCount()
                .frame(height: scrolls ? BeatLayout.naturalHeight(meter: model.click.meter, grouping: model.click.grouping) : nil)
            Fader(value: Double(model.bpm),
                  range: Double(AppModel.tempoRange.lowerBound)...Double(AppModel.tempoRange.upperBound), step: 1,
                  spoken: "\(model.bpm) BPM") {
                model.setTempo(Int($0.rounded()))
            }
            .accessibilityLabel("Tempo")
            .padding(.horizontal, FrameMetrics.margin)
        }
    }
}
