import Foundation
import Testing
@testable import ClickPocket

@MainActor @Suite(.serialized)
struct ThemeTests {
    /// The theme `ThemeStore` opens with when `saved` is what's remembered; it then puts back
    /// what was there.
    private func opened(saved: String?) -> ThemeID {
        let defaults = UserDefaults.standard, key = "theme"
        let before = defaults.string(forKey: key), id = Theme.id, current = Theme.current
        defer { defaults.set(before, forKey: key); Theme.id = id; Theme.current = current }
        defaults.set(saved, forKey: key)
        let store = ThemeStore()
        #expect(Theme.id == store.id)
        return store.id
    }

    @Test(arguments: ["tg12345", "porta244"]) func aRemovedThemeOpensInRosewood(_ saved: String) {
        #expect(opened(saved: saved) == .rosewood)
    }

    @Test(arguments: ThemeID.allCases) func aSavedThemeOpensAgain(_ id: ThemeID) {
        #expect(opened(saved: id.rawValue) == id)
    }

    @Test func theFirstThemeIsRosewood() {
        #expect(opened(saved: nil) == .rosewood)
        #expect(ThemeID.allCases == [.rosewood, .synthwave, .midnight])
    }
}
