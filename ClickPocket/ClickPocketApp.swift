import SwiftUI

@main
struct ClickPocketApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            BasicClickView()
                .environment(model)
        }
    }
}
