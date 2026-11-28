import SwiftUI

@main
struct ClickPocketApp: App {
    @State private var model = AppModel()
    @State private var themes = ThemeStore()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            // Rebuilt when the theme changes: views read `Theme` as constants.
            RootView()
                .id(themes.id)
                .environment(model)
                .environment(themes)
                .tint(Theme.brassHi)
                .foregroundStyle(Theme.ivory)
                .font(.ui(.body))
                .preferredColorScheme(Theme.current.light ? .light : .dark)
        }
        .onChange(of: phase) { _, now in
            if now != .active { model.saveNow() }
        }
    }
}
