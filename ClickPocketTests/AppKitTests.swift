import Foundation
import Testing
@testable import ClickPocket

/// Stands in for the audio: it notes what it's asked to play, and makes no sound. Its loads
/// wait until the test finishes them.
@MainActor
private final class SilentAudio: AudioPlaying {
    var onStopped: (() -> Void)?
    var renderLead: TimeInterval { 0 }
    var pattern: Pattern?
    var triggered: [SoundID] = []
    /// Sounds that still need decoding.
    var undecoded: Set<SoundID> = []
    var loads: [(sounds: [SoundID], finish: CheckedContinuation<Void, Never>)] = []

    func setTempo(_ bpm: Double) {}
    func setPattern(_ new: Pattern) { pattern = new }
    func setGap(_ new: Gap) {}
    func start() throws {}
    func stop() {}
    func trigger(_ sound: SoundID, velocity: Groove.Velocity?, gain: Float, choke: Int32) throws { triggered.append(sound) }
    func unloaded(_ sounds: [SoundID]) -> [SoundID] { sounds.filter(undecoded.contains) }
    func load(_ sounds: [SoundID]) async { await withCheckedContinuation { loads.append((sounds, $0)) } }
    func currentPosition() -> PlayPosition? { nil }

    func finish(_ i: Int) throws {
        try #require(loads.indices.contains(i))
        undecoded.subtract(loads[i].sounds)
        loads[i].finish.resume()
    }

    /// The drums in the pattern it has.
    var drums: Set<String> { Set((pattern?.events ?? []).map(\.sound.rawValue).filter { $0.hasSuffix(".kick") }) }
}

/// The 808 throughout: the one kit besides Tight whose sounds every build has.
@MainActor
final class AppKitTests {
    private let folder: URL
    private let audio = SilentAudio()
    private let kick808 = SoundID("808.kick")

    init() {
        folder = FileManager.default.temporaryDirectory.appending(path: "AppKitTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func app() -> AppModel { AppModel(library: Library(folder: folder), engine: audio) }

    private func groove808() -> Setup {
        var setup = Setup()
        setup.mode = .groove
        setup.groove.kit = .eightOhEight
        return setup
    }

    private func settle() async {
        for _ in 0..<20 { await Task.yield() }
    }

    @Test func newGroovesUseTight() {
        #expect(Groove().kit == .tight && Setup().groove.kit == .tight)
    }

    @Test func launchFollowsTheSavedKit() {
        Library(folder: folder).saveCurrent(.init(setup: groove808(), presetID: nil))
        _ = app()
        #expect(audio.drums == ["808.kick"])
    }

    @Test func loadingAPresetFollowsItsKit() {
        let model = app()
        model.setMode(.groove)
        #expect(audio.drums == ["kit.kick"])
        model.load(Library(folder: folder).add("808", setup: groove808()))
        #expect(audio.drums == ["808.kick"])
    }

    @Test func settingTheKitChangesThePatternAndThePads() {
        let model = app()
        model.setMode(.groove)
        model.setKit(.eightOhEight)
        #expect(audio.drums == ["808.kick"])
        model.hitPad(0, velocity: .hard)
        #expect(audio.triggered == [kick808])
    }

    @Test func thePatternAndPadsChangeOnceTheKitHasLoaded() async throws {
        let model = app()
        model.setMode(.groove)
        audio.undecoded = [kick808]
        model.setKit(.eightOhEight)
        await settle()
        model.hitPad(0, velocity: .hard)
        #expect(audio.drums == ["kit.kick"] && audio.triggered == [.kick])
        try audio.finish(0)
        await settle()
        #expect(audio.drums == ["808.kick"])
        model.hitPad(0, velocity: .hard)
        #expect(audio.triggered == [.kick, kick808])
    }

    @Test func aKitSwitchLoadsEachSoundOnce() async throws {
        let model = app()
        model.setMode(.groove)
        audio.undecoded = [kick808, SoundID("808.snare")]
        model.updateGroove { $0.pads[5].sound = .kick }
        model.setKit(.eightOhEight)
        await settle()
        #expect(audio.loads.count == 1)
        #expect(audio.loads.first?.sounds.map(\.rawValue).sorted() == ["808.kick", "808.snare"])
        try audio.finish(0)
        await settle()
    }

    @Test func editsDontRestartALoadButAChangedSoundIsLoadedFirst() async throws {
        let model = app()
        model.setMode(.groove)
        audio.undecoded = [kick808, SoundID("808.crash")]
        model.setKit(.eightOhEight)
        await settle()
        for i in 1...50 {
            model.updateGroove { $0.pads[0].volume = Double(i) / 100 }
            await settle()
        }
        #expect(audio.loads.count == 1)
        model.updateGroove { $0.pads[5].sound = .crash }
        await settle()
        #expect(audio.loads.count == 2)
        try audio.finish(0)
        await settle()
        #expect(audio.drums == ["kit.kick"])
        try audio.finish(1)
        await settle()
        #expect(audio.drums == ["808.kick"] && audio.undecoded.isEmpty)
    }
}
