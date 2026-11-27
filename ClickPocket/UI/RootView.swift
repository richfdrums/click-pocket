import SwiftUI

/// Click or Groove, switched at the top. Both play through the same engine, tempo and gap.
struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            Picker("Mode", selection: Binding(get: { model.mode }, set: { model.setMode($0) })) {
                ForEach(AppModel.Mode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.top, 8)
            switch model.mode {
            case .click: BasicClickView()
            case .groove: GrooveView()
            }
        }
    }
}
