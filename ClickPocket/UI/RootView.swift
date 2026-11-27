import SwiftUI

/// Click or Groove, switched at the top, and the theme. Both modes play through the same
/// engine, tempo and gap.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var showTheme = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                KeySegmented(selection: Binding(get: { model.mode }, set: { model.setMode($0) }),
                             options: AppModel.Mode.allCases, label: \.title)
                Button { showTheme = true } label: {
                    Image(systemName: "paintpalette").font(.body.weight(.semibold)).frame(width: 40, height: 40)
                }
                .buttonStyle(KeyButtonStyle(round: true))
                .accessibilityLabel("Theme")
            }
            .padding(.horizontal)
            .padding(.top, 8)
            switch model.mode {
            case .click: BasicClickView()
            case .groove: GrooveView()
            }
        }
        .background(ThemedBackground())
        .sheet(isPresented: $showTheme) { ThemeSheet().presentationDetents([.medium, .large]) }
    }
}
