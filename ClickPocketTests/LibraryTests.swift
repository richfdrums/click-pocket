import Foundation
import Testing
@testable import ClickPocket

@MainActor
final class LibraryTests {
    private var folders: [URL] = []

    deinit {
        for url in folders { try? FileManager.default.removeItem(at: url) }
    }

    private func folder() -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "LibraryTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        folders.append(url)
        return url
    }

    private func groove7_8() -> Setup {
        var s = Setup()
        s.mode = .groove
        s.bpm = 132
        s.groove.setMeter(Meter(7, 8))
        s.groove.cycle(pad: 3, step: 2)
        s.gap = Gap(isOn: true, playBars: 3, muteBars: 1)
        return s
    }

    @Test func presetsSurviveARelaunch() throws {
        let dir = folder()
        let a = Library(folder: dir)
        let saved = a.add("Seven", setup: groove7_8())
        a.add("Another", setup: Setup())
        let b = Library(folder: dir)
        #expect(b.presets.map(\.name) == ["Another", "Seven"])
        #expect(b.preset(saved.id)?.setup == groove7_8())
    }

    @Test func renameDuplicateDelete() {
        let lib = Library(folder: folder())
        let p = lib.add("  Funk  ", setup: Setup())
        #expect(lib.preset(p.id)?.name == "Funk")
        lib.rename(p.id, to: "Ballad")
        #expect(lib.preset(p.id)?.name == "Ballad")
        let copy = lib.duplicate(p.id)
        #expect(copy?.name == "Ballad copy" && copy?.id != p.id)
        lib.delete(p.id)
        #expect(lib.presets.map(\.name) == ["Ballad copy"])
    }

    @Test func freeNamesCountUp() {
        let lib = Library(folder: folder())
        lib.add("Groove", setup: Setup())
        lib.add("Groove 2", setup: Setup())
        #expect(lib.freeName("Groove") == "Groove 3")
        #expect(lib.freeName("New") == "New")
        #expect(lib.freeName("   ") == "Untitled")
    }

    @Test func theSetupInUseComesBack() {
        let dir = folder()
        let lib = Library(folder: dir)
        let p = lib.add("Seven", setup: groove7_8())
        lib.saveCurrent(.init(setup: groove7_8(), presetID: p.id))
        let current = Library(folder: dir).loadCurrent()
        #expect(current?.setup == groove7_8())
        #expect(current?.presetID == p.id)
    }

    @Test func aPresetThatsGoneIsForgotten() {
        let dir = folder()
        let lib = Library(folder: dir)
        lib.saveCurrent(.init(setup: Setup(), presetID: UUID()))
        #expect(lib.loadCurrent()?.presetID == nil)
    }

    @Test func anUnreadableFileIsntSavedOver() throws {
        let dir = folder()
        let file = dir.appending(path: "presets.json")
        try Data("not json".utf8).write(to: file)
        let lib = Library(folder: dir)
        #expect(lib.loadError != nil)
        lib.add("New", setup: Setup())
        #expect(try String(contentsOf: file, encoding: .utf8) == "not json")
    }

    @Test func partsThatDontAgreeGoBackToDefaults() throws {
        // A groove written with 8 pads, a 3-beat click with 4 levels, and a tempo out of range.
        var json = try JSONSerialization.jsonObject(with: JSONEncoder.library.encode(groove7_8())) as! [String: Any]
        var groove = json["groove"] as! [String: Any]
        groove["hits"] = Array(repeating: Array(repeating: NSNull(), count: 7), count: 8)
        json["groove"] = groove
        var click = json["click"] as! [String: Any]
        click["meter"] = ["beats": 3, "unit": 4]
        json["click"] = click
        json["bpm"] = 999
        let decoded = try JSONDecoder.library.decode(Setup.self, from: JSONSerialization.data(withJSONObject: json))
        let checked = decoded.checked()
        #expect(checked.groove == Groove())
        #expect(checked.click == BasicClick())
        #expect(checked.bpm == AppModel.tempoRange.upperBound)
        #expect(checked.gap == groove7_8().gap)
    }
}
