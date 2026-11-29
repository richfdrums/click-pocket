import SwiftUI

/// Click or Groove, switched at the top, the library, and a menu (the theme, for now), with the
/// preset in use under them. Both modes play through the same engine, tempo and gap.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var showTheme = false
    // A `-sheet library` launch argument opens it (for screenshots).
    @State private var showLibrary = UserDefaults.standard.string(forKey: "sheet") == "library"

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                KeySegmented(selection: Binding(get: { model.mode }, set: { model.setMode($0) }),
                             options: AppModel.Mode.allCases, label: \.title)
                Button { showLibrary = true } label: {
                    // Material Icons' library_music (Apache 2.0): a stack of records.
                    Image("LibraryMusic").resizable().scaledToFit().frame(width: 20, height: 20)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(KeyButtonStyle(round: true))
                .accessibilityLabel("Library")
                Menu {
                    Button("Theme", systemImage: "circle.lefthalf.filled") { showTheme = true }
                } label: {
                    Image(systemName: "ellipsis").font(.ui(.body, .bold))
                        .frame(width: 40, height: 40)
                        .foregroundStyle(KeyBackground.text())
                        .background(KeyBackground(round: true))
                }
                .accessibilityLabel("More")
            }
            .padding(.horizontal)
            .padding(.top, 8)
            if let preset = model.currentPreset {
                Button { showLibrary = true } label: {
                    HStack(spacing: 6) {
                        Text(preset.name).font(.ui(.subheadline, .semibold)).foregroundStyle(Theme.ivory).lineLimit(1)
                        if model.isEdited {
                            Text("edited").font(.ui(.caption)).foregroundStyle(Theme.brassHi)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal)
                .padding(.top, 6)
                .accessibilityLabel("Preset \(preset.name)\(model.isEdited ? ", edited" : "")")
                .accessibilityHint("Opens the library")
            }
            switch model.mode {
            case .click: BasicClickView()
            case .groove: GrooveView()
            }
        }
        .background(ThemedBackground())
        .sheet(isPresented: $showLibrary) { LibrarySheet() }
        .sheet(isPresented: $showTheme) { ThemeSheet().presentationDetents([.medium, .large]) }
    }
}
