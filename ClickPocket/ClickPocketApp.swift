import SwiftUI

@main
struct ClickPocketApp: App {
    @State private var model = AppModel()
    @State private var themes = ThemeStore()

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
    }
}
