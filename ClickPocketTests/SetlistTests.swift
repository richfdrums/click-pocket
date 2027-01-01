import Foundation
import Testing
@testable import ClickPocket

/// Stands in for the audio and notes what it's asked: the tempo, pattern and gap it holds, and each
/// Play and Stop.
@MainActor
private final class RecordingAudio: AudioPlaying {
    var onStopped: (() -> Void)?
    var renderLead: TimeInterval { 0 }
    var tempo = 0.0
    var pattern: Pattern?
    var gap = Gap()
    /// The tempo and pattern the engine held at each start.
    var starts: [(tempo: Double, pattern: Pattern?)] = []
    var stops = 0

    func setTempo(_ bpm: Double) { tempo = bpm }
    func setPattern(_ new: Pattern) { pattern = new }
    func setGap(_ new: Gap) { gap = new }
    func start() throws { starts.append((tempo, pattern)) }
    func stop() { stops += 1 }
    func trigger(_ sound: SoundID, velocity: Groove.Velocity?, gain: Float, choke: Int32) throws {}
    func unloaded(_ sounds: [SoundID]) -> [SoundID] { [] }
    func load(_ sounds: [SoundID]) async {}
    func currentPosition() -> PlayPosition? { nil }
}

/// A write that works until it's told not to.
@MainActor
private final class Disk {
    var fails = false
    struct Full: LocalizedError { var errorDescription: String? { "The disk is full" } }

    var writer: (Data, URL) throws -> Void {
        { [self] data, url in
            if fails { throw Full() }
            try data.write(to: url, options: .atomic)
        }
    }
}

@MainActor
final class SetlistTests {
    private let folder: URL
    private let audio = RecordingAudio()
    private let disk = Disk()
    private let suite = "SetlistTests-\(UUID().uuidString)"

    init() {
        folder = FileManager.default.temporaryDirectory.appending(path: "SetlistTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private var setlistsFile: URL { folder.appending(path: "setlists.json") }
    private func store() -> SetlistStore { SetlistStore(folder: folder, writer: disk.writer) }
    private func app(_ setlists: SetlistStore? = nil) -> AppModel {
        AppModel(library: Library(folder: folder), setlists: setlists ?? store(), engine: audio,
                 defaults: UserDefaults(suiteName: suite)!)
    }

    /// A setlist of three songs, the middle one in 3.
    @discardableResult
    private func threeSongs(_ store: SetlistStore) throws -> Setlist {
        let list = try #require(store.add("Friday"))
        store.addSong(to: list.id, name: "Moon River", bpm: 88)
        store.addSong(to: list.id, name: "Waltz for Debby", bpm: 140, beats: 3)
        store.addSong(to: list.id, name: "Take Five", bpm: 172, beats: 5)
        return try #require(store.setlist(list.id))
    }

    // MARK: Saving

    @Test func setlistsSurviveARelaunch() throws {
        let a = store()
        let list = try threeSongs(a)
        a.add("Brunch")
        let b = store()
        #expect(b.setlists.map(\.name) == ["Brunch", "Friday"])
        let back = try #require(b.setlist(list.id))
        #expect(back.songs == list.songs)
        #expect(back.songs.map(\.beats) == [4, 3, 5])
        #expect(back.songs.map(\.bpm) == [88, 140, 172])
        // A version number, so a later format can tell.
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: setlistsFile)) as? [String: Any]
        #expect(json?["version"] as? Int == 1)
    }

    @Test func aBlankSongNameIsNumbered() throws {
        let s = store()
        let list = try #require(s.add("Gig"))
        s.addSong(to: list.id, name: "  ", bpm: 100)
        s.addSong(to: list.id, name: "Named", bpm: 100)
        s.addSong(to: list.id, name: "", bpm: 100)
        #expect(s.setlist(list.id)?.songs.map(\.name) == ["Song 1", "Named", "Song 3"])
    }

    @Test func renameDuplicateDelete() throws {
        let s = store()
        let list = try threeSongs(s)
        s.rename(list.id, to: "  Saturday ")
        #expect(s.setlist(list.id)?.name == "Saturday")
        let copy = try #require(s.duplicate(list.id))
        #expect(copy.name == "Saturday 2" && copy.id != list.id)
        #expect(copy.songs.map(\.name) == list.songs.map(\.name))
        #expect(Set(copy.songs.map(\.id)).isDisjoint(with: list.songs.map(\.id)))
        s.delete(list.id)
        #expect(store().setlists.map(\.name) == ["Saturday 2"])
    }

    @Test func songsOutOfRangeAreBroughtIn() throws {
        let raw = """
        {"version": 1, "setlists": [{"id": "\(UUID())", "name": "Old", "modified": "2026-12-01T10:00:00Z", "songs": [
          {"id": "\(UUID())", "name": "Fast", "bpm": 999, "beats": 12},
          {"id": "\(UUID())", "name": "Slow", "bpm": -4, "beats": 1},
          {"id": "\(UUID())", "name": "  ", "bpm": 100, "beats": 4}]}]}
        """
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(raw.utf8).write(to: setlistsFile)
        let songs = try #require(store().setlists.first?.songs)
        #expect(songs.map(\.bpm) == [300, 20, 100])
        #expect(songs.map(\.beats) == [8, 2, 4])
        #expect(songs[2].name == "Song 3")
    }

    @Test func addingASongBringsItsValuesIn() throws {
        let s = store()
        let list = try #require(s.add("Gig"))
        s.addSong(to: list.id, name: String(repeating: "x", count: 90), bpm: 5000, beats: 1)
        let song = try #require(s.setlist(list.id)?.songs.first)
        #expect(song.bpm == 300 && song.beats == 2 && song.name.count == 60)
    }

    // MARK: Order

    @Test func reorderingIsKept() throws {
        let s = store()
        let list = try threeSongs(s)
        s.moveSongs(in: list.id, from: [2], to: 0)
        #expect(s.setlist(list.id)?.songs.map(\.name) == ["Take Five", "Moon River", "Waltz for Debby"])
        s.moveSongs(in: list.id, from: [0], to: 3)
        #expect(s.setlist(list.id)?.songs.map(\.name) == ["Moon River", "Waltz for Debby", "Take Five"])
        s.moveSongs(in: list.id, from: [1], to: 0)
        s.deleteSongs(in: list.id, at: [2])
        #expect(store().setlist(list.id)?.songs.map(\.name) == ["Waltz for Debby", "Moon River"])
    }

    @Test func changingASongKeepsItsPlace() throws {
        let s = store()
        let list = try threeSongs(s)
        var song = list.songs[1]
        song.bpm = 150
        song.beats = 6
        s.updateSong(in: list.id, song: song)
        let now = try #require(store().setlist(list.id))
        #expect(now.songs.map(\.id) == list.songs.map(\.id))
        #expect(now.songs[1].bpm == 150 && now.songs[1].beats == 6)
    }

    // MARK: The library's tabs

    @Test func theLibraryOpensOnTheTabUsedLast() throws {
        let defaults = try #require(UserDefaults(suiteName: suite))
        #expect(LibrarySheet.Tab.opening(defaults) == .presets)
        defaults.set(LibrarySheet.Tab.setlists.rawValue, forKey: LibrarySheet.Tab.key)
        #expect(LibrarySheet.Tab.opening(defaults) == .setlists)
        defaults.set("something else", forKey: LibrarySheet.Tab.key)
        #expect(LibrarySheet.Tab.opening(defaults) == .presets)
    }

    // MARK: The song's click

    @Test func aSongCountsItsBeatsInOneSound() {
        for beats in Song.beatRange {
            let p = Song(name: "S", bpm: 100, beats: beats).pattern(sound: .cowbell)
            #expect(p.length == Double(beats) && p.barLength == Double(beats))
            #expect(p.events.map(\.offset) == (0..<beats).map(Double.init))
            #expect(p.events.allSatisfy { $0.sound == .cowbell && $0.gain == 1 })
        }
    }

    @Test func theStagesSoundIsItsOwnAndRemembered() throws {
        let model = app()
        model.update { $0.beat.sound = .beep }
        let click = model.click
        model.openStage(try threeSongs(model.setlists))
        #expect(model.stageSound == .beep)
        model.setStageSound(.cowbell)
        #expect(audio.pattern?.events.map(\.sound) == Array(repeating: .cowbell, count: 4))
        model.nextSong()
        #expect(audio.pattern?.events.map(\.sound) == Array(repeating: .cowbell, count: 3))
        #expect(model.click == click)
        model.closeStage()
        #expect(audio.pattern == click.pattern())
        #expect(app().stageSound == .cowbell)
    }

    @Test func aSoundThatsGoneIsntSilentOnStage() {
        let model = app()
        model.setStageSound(.user("Gone/\(UUID().uuidString).wav"))
        #expect(model.stageSound == .woodblock)
        model.setStageSound(SoundID("no.such.sound"))
        #expect(model.stageSound == .woodblock)
    }

    // MARK: The stage

    @Test func theStageOpensStoppedOnSongOne() throws {
        let model = app()
        let list = try threeSongs(model.setlists)
        model.openStage(list)
        #expect(model.stage?.index == 0 && !model.isPlaying)
        #expect(audio.tempo == 88 && audio.starts.isEmpty)
        #expect(audio.pattern?.length == 4)
    }

    @Test func anEmptySetlistHasNoStage() throws {
        let model = app()
        let list = try #require(model.setlists.add("Empty"))
        model.openStage(list)
        #expect(model.stage == nil)
    }

    @Test func stoppedNextAndPreviousStayStopped() throws {
        let model = app()
        model.openStage(try threeSongs(model.setlists))
        model.previousSong()
        #expect(model.stage?.index == 0)
        model.nextSong()
        #expect(model.stage?.index == 1 && !model.isPlaying)
        #expect(audio.tempo == 140 && audio.pattern?.length == 3)
        model.nextSong()
        model.nextSong()
        #expect(model.stage?.index == 2 && !model.isPlaying)
        #expect(audio.tempo == 172 && audio.pattern?.length == 5)
        model.previousSong()
        #expect(model.stage?.index == 1)
        #expect(audio.starts.isEmpty && !model.isPlaying)
    }

    @Test func playingNextStartsTheNewSongAtOnceAtItsTempo() throws {
        let model = app()
        model.openStage(try threeSongs(model.setlists))
        model.play()
        #expect(audio.starts.map(\.tempo) == [88])
        model.nextSong()
        model.nextSong()
        #expect(model.isPlaying && model.stage?.index == 2)
        // Each start found the next song's tempo and count already on the engine.
        #expect(audio.starts.map(\.tempo) == [88, 140, 172])
        #expect(audio.starts.map { $0.pattern?.length } == [4, 3, 5])
        // At the last song Next does nothing: no restart.
        model.nextSong()
        #expect(audio.starts.count == 3 && model.isPlaying)
        model.previousSong()
        #expect(audio.starts.map(\.tempo) == [88, 140, 172, 140] && model.isPlaying)
        model.goToSong(0)
        #expect(audio.starts.last?.tempo == 88 && model.stage?.index == 0)
        model.previousSong()
        #expect(audio.starts.count == 5)
    }

    @Test func pickingASongWhilePlayingCarriesOn() throws {
        let model = app()
        model.openStage(try threeSongs(model.setlists))
        model.play()
        model.goToSong(2)
        #expect(model.isPlaying && audio.starts.last?.tempo == 172)
        model.goToSong(7)
        #expect(model.stage?.index == 2)
    }

    @Test func theStageClickHasNoGapAndNoSubdivision() throws {
        let model = app()
        model.setGap(Gap(isOn: true, playBars: 1, muteBars: 1))
        model.update { $0.setSubdivision(.four) }
        model.openStage(try threeSongs(model.setlists))
        #expect(audio.gap == Gap())
        #expect(audio.pattern?.events.count == 4)
    }

    @Test func theMainSetupIsTheSameAfterTheStage() throws {
        let model = app()
        model.setTempo(132)
        model.setGap(Gap(isOn: true, playBars: 3, muteBars: 1))
        model.update { $0.setSubdivision(.two) }
        let preset = model.library.add("Main", setup: model.setup)
        model.load(preset)
        let before = model.setup
        let pattern = audio.pattern
        model.openStage(try threeSongs(model.setlists))
        model.play()
        model.nextSong()
        // Something that would move the main tempo, if it reached it.
        model.saveNow()
        model.stop()
        model.closeStage()
        #expect(model.setup == before && model.presetID == preset.id && !model.isEdited)
        #expect(model.bpm == 132 && model.stage == nil && !model.isPlaying)
        #expect(audio.tempo == 132 && audio.pattern == pattern && audio.gap == before.gap)
    }

    @Test func currentJsonNeverHoldsASongsTempo() throws {
        let model = app()
        model.setTempo(101)
        model.saveNow()
        model.openStage(try threeSongs(model.setlists))
        model.play()
        model.nextSong()
        // The app goes to the background, and is killed, with the stage open.
        model.saveNow()
        #expect(Library(folder: folder).loadCurrent()?.setup.bpm == 101)
        let reopened = app()
        #expect(reopened.bpm == 101 && reopened.stage == nil)
    }

    @Test func leavingStopsTheClick() throws {
        let model = app()
        model.openStage(try threeSongs(model.setlists))
        model.play()
        model.closeStage()
        #expect(!model.isPlaying && audio.stops == 1 && model.stage == nil)
    }

    @Test func mainChangesWhileOnStageDontReachTheEngine() throws {
        let model = app()
        model.openStage(try threeSongs(model.setlists))
        model.setTempo(150)
        model.setGap(Gap(isOn: true))
        #expect(audio.tempo == 88 && audio.gap == Gap())
        model.closeStage()
        #expect(audio.tempo == 150 && audio.gap.isOn)
    }

    @Test func startingWhilePlayingThatFailsStopsTheStage() throws {
        struct Broken: Error {}
        @MainActor final class Failing: AudioPlaying {
            var onStopped: (() -> Void)?
            var renderLead: TimeInterval { 0 }
            var starts = 0
            func setTempo(_ bpm: Double) {}
            func setPattern(_ new: Pattern) {}
            func setGap(_ new: Gap) {}
            func start() throws { starts += 1; if starts > 1 { throw Broken() } }
            func stop() {}
            func trigger(_ sound: SoundID, velocity: Groove.Velocity?, gain: Float, choke: Int32) throws {}
            func unloaded(_ sounds: [SoundID]) -> [SoundID] { [] }
            func load(_ sounds: [SoundID]) async {}
            func currentPosition() -> PlayPosition? { nil }
        }
        let model = AppModel(library: Library(folder: folder), setlists: store(), engine: Failing())
        model.openStage(try threeSongs(model.setlists))
        model.play()
        model.nextSong()
        #expect(!model.isPlaying && model.errorMessage != nil && model.stage?.index == 1)
    }

    // MARK: Presets and files

    @Test func deletingAPresetLeavesSetlistsAlone() throws {
        let model = app()
        let list = try threeSongs(model.setlists)
        let preset = model.library.add("Seven", setup: Setup())
        model.load(preset)
        let setlistsBefore = try Data(contentsOf: setlistsFile)
        model.deletePreset(preset.id)
        #expect(model.library.presets.isEmpty)
        #expect(try Data(contentsOf: setlistsFile) == setlistsBefore)
        #expect(model.setlists.setlist(list.id) == list)
        // From the file (its dates lose their fractions of a second).
        let reloaded = try #require(store().setlist(list.id))
        #expect(reloaded.name == list.name && reloaded.songs == list.songs)
    }

    @Test func setlistsDontTouchThePresetFiles() throws {
        let model = app()
        model.library.add("Seven", setup: Setup())
        model.saveNow()
        let presets = try Data(contentsOf: folder.appending(path: "presets.json"))
        let current = try Data(contentsOf: folder.appending(path: "current.json"))
        let list = try threeSongs(model.setlists)
        model.openStage(list)
        model.nextSong()
        model.closeStage()
        model.setlists.delete(list.id)
        #expect(try Data(contentsOf: folder.appending(path: "presets.json")) == presets)
        #expect(try Data(contentsOf: folder.appending(path: "current.json")) == current)
        #expect(Library(folder: folder).presets.map(\.name) == ["Seven"])
    }

    @Test func anUnreadableFileIsNeverWrittenOver() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let junk = Data("{ this is not json".utf8)
        try junk.write(to: setlistsFile)
        let s = store()
        #expect(s.setlists.isEmpty)
        #expect(s.loadError?.contains("couldn't be read") == true)
        #expect(!s.canEdit)
        #expect(s.add("New") == nil)
        #expect(s.saveFailure == nil)
        #expect(try Data(contentsOf: setlistsFile) == junk)
        s.retry()
        #expect(try Data(contentsOf: setlistsFile) == junk)
    }

    @Test func aFileFromANewerVersionIsNeverWrittenOver() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let newer = Data(#"{"version": 2, "setlists": []}"#.utf8)
        try newer.write(to: setlistsFile)
        let s = store()
        #expect(s.loadError != nil && !s.canEdit)
        #expect(s.add("New") == nil)
        #expect(try Data(contentsOf: setlistsFile) == newer)
    }

    @Test func aFailedSaveIsToldAndARetryWorks() throws {
        let s = store()
        let list = try #require(s.add("Gig"))
        disk.fails = true
        s.addSong(to: list.id, name: "Lost for now", bpm: 90)
        let failure = try #require(s.saveFailure)
        #expect(failure.name == "Gig" && failure.reason == "The disk is full" && !failure.acknowledged)
        // What's on screen is kept, though the file isn't.
        #expect(s.setlist(list.id)?.songs.count == 1)
        #expect(store().setlist(list.id)?.songs.isEmpty == true)
        s.acknowledgeFailure()
        #expect(s.saveFailure?.acknowledged == true)
        // Trying again while it still fails says so again.
        s.retry()
        #expect(s.saveFailure?.acknowledged == false)
        disk.fails = false
        s.retry()
        #expect(s.saveFailure == nil)
        #expect(store().setlist(list.id)?.songs.map(\.name) == ["Lost for now"])
    }

    @Test func aLaterSuccessfulSaveClearsAFailure() throws {
        let s = store()
        let list = try #require(s.add("Gig"))
        disk.fails = true
        s.rename(list.id, to: "Gig 2")
        #expect(s.saveFailure != nil)
        disk.fails = false
        s.addSong(to: list.id, name: "Next change", bpm: 100)
        #expect(s.saveFailure == nil)
        let back = store().setlist(list.id)
        #expect(back?.name == "Gig 2" && back?.songs.count == 1)
    }

    @Test func aFailedFirstSaveNamesTheSetlist() {
        disk.fails = true
        let s = store()
        s.add("Brand new")
        #expect(s.saveFailure?.name == "Brand new")
        #expect(!FileManager.default.fileExists(atPath: setlistsFile.path(percentEncoded: false)))
    }
}
