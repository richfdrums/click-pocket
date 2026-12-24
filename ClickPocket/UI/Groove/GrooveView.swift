import SwiftUI

/// The groove pad: the pattern as a step grid, or 6 pads to play and record live.
struct GrooveView: View {
    @Binding var surface: Surface

    enum Surface: String, CaseIterable, Identifiable {
        case steps = "Steps", pads = "Pads"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 14) {
            KeySegmented(selection: $surface, options: Surface.allCases, label: \.rawValue)
                .accessibilityElement(children: .contain)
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
