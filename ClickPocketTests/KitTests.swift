import Foundation
import Testing
@testable import ClickPocket

/// main-presets.json and main-current.json were written by the app before it had kits (main at
/// eb06b62), through Library. Don't rewrite them with a newer app: they stand for the files
/// people already have.
private func fixture(_ name: String) throws -> Data {
    final class Here {}
    let url = try #require(Bundle(for: Here.self).url(forResource: name, withExtension: "json"))
    return try Data(contentsOf: url)
}

private func object(_ data: Data) throws -> NSDictionary {
    try #require(try JSONSerialization.jsonObject(with: data) as? NSDictionary)
}

/// `value` with every "kit" key gone.
private func withoutKits(_ value: Any) -> Any {
    if let d = value as? [String: Any] { return d.filter { $0.key != "kit" }.mapValues(withoutKits) }
    if let a = value as? [Any] { return a.map(withoutKits) }
    return value
}

@MainActor
final class SavedKitTests {
    private let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "SavedKitTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func install(_ fixtureName: String, as file: String) throws {
        try fixture(fixtureName).write(to: folder.appending(path: file))
    }

    @Test func presetsFromBeforeKitsLoadWithNothingLost() throws {
        try install("main-presets", as: "presets.json")
        let library = Library(folder: folder)
        #expect(library.loadError == nil)
        #expect(library.presets.map(\.name) == ["Click with drums", "Mixed sounds", "Rock two bars", "Seven"])
        #expect(library.presets.allSatisfy { $0.setup.groove.kit == .tight })
        #expect(library.presets[1].setup.groove.pads.map(\.sound.rawValue)
            == ["kit.rimshot", "kit.hatPedal", "elec.kick", "elec.hatOpen", "elec.clap", "user:Pack/Snare 1.wav"])

        // Saved again, the file is the old one plus each groove's kit.
        library.rename(library.presets[0].id, to: library.presets[0].name)
        let saved = try Data(contentsOf: folder.appending(path: "presets.json"))
        let old = try object(fixture("main-presets"))
        #expect(try withoutKits(object(saved)) as? NSDictionary == old)
    }

    @Test func theSetupInUseFromBeforeKitsLoadsWithNothingLost() throws {
        try install("main-presets", as: "presets.json")
        try install("main-current", as: "current.json")
        let library = Library(folder: folder)
        let current = try #require(library.loadCurrent())
        #expect(current.setup.groove.kit == .tight)
        #expect(library.preset(current.presetID)?.name == "Mixed sounds")
        #expect(current.setup == library.preset(current.presetID)?.setup)
        let saved = try JSONEncoder.library.encode(current)
        #expect(try withoutKits(object(saved)) as? NSDictionary == object(fixture("main-current")))
    }

    @Test(arguments: DrumKit.allCases)
    func aKitSurvivesARelaunch(_ kit: DrumKit) throws {
        var setup = Setup()
        setup.groove.kit = kit
        setup.groove.cycle(pad: 4, step: 1)
        let id = Library(folder: folder).add("Kit", setup: setup).id
        #expect(Library(folder: folder).preset(id)?.setup == setup)
    }

    @Test(arguments: DrumKit.allCases)
    func the808ClapIsSavedAsItself(_ kit: DrumKit) throws {
        var setup = Setup()
        setup.groove.kit = kit
        setup.groove.pads[1].sound = .clap808
        let id = Library(folder: folder).add("Clap", setup: setup).id
        let text = try String(contentsOf: folder.appending(path: "presets.json"), encoding: .utf8)
        #expect(text.contains("\"808.clap\""))
        #expect(Library(folder: folder).preset(id)?.setup == setup)
    }

    @Test func kitNamesInFiles() {
        #expect(DrumKit.allCases.map(\.rawValue) == ["tight", "bap", "jazz", "modern", "808"])
    }

    @Test(arguments: ["\"gated-80s\"", "7", "null"])
    func anUnknownKitPlaysTightAndLosesNothingElse(_ value: String) throws {
        var setup = Setup()
        setup.mode = .groove
        setup.groove.setMeter(Meter(7, 8))
        setup.groove.kit = .jazz
        let id = Library(folder: folder).add("From later", setup: setup).id
        let file = folder.appending(path: "presets.json")
        let text = try String(contentsOf: file, encoding: .utf8)
        #expect(text.contains("\"jazz\""))
        try text.replacingOccurrences(of: "\"jazz\"", with: value).write(to: file, atomically: true, encoding: .utf8)

        let library = Library(folder: folder)
        #expect(library.loadError == nil)
        setup.groove.kit = .tight
        #expect(library.preset(id)?.setup == setup)
    }
}

struct DrumKitTests {
    private let snare = SoundID.snare

    /// The kit's own drum where the build has it; the samples for bap, jazz and modern may not
    /// be in yet.
    private func expected(_ kit: DrumKit, _ piece: DrumPiece) -> SoundID {
        SoundCatalog.info(kit.ownID(piece)) == nil ? piece.id : kit.ownID(piece)
    }

    @Test(arguments: DrumKit.allCases)
    func aGrooveDrumBecomesItsKits(_ kit: DrumKit) {
        for piece in DrumPiece.allCases { #expect(kit.sound(for: piece.id) == expected(kit, piece)) }
        for other in ["perc.conga", "elec.kick", "elec.clap", "woodblock", "user:kit.snare.wav"] {
            #expect(kit.sound(for: SoundID(other)) == SoundID(other))
        }
        var g = Groove()
        g.kit = kit
        #expect(g.pads == Groove().pads)  // changing kit never edits the pads
        #expect(g.pattern().events.filter { $0.sound == expected(kit, .snare) }.map(\.offset) == [1, 3])
        #expect(g.pattern(in: .tight) == Groove().pattern())
    }

    @Test func the808IsAlwaysThere() {
        #expect(DrumKit.eightOhEight.sound(for: snare) == SoundID("808.snare"))
        for piece in DrumPiece.allCases {
            #expect(SoundCatalog.info(DrumKit.eightOhEight.ownID(piece)) != nil)
        }
    }

    @Test(arguments: [44_100.0, 48_000.0])
    func the808Renders(_ rate: Double) {
        for piece in DrumPiece.allCases {
            let samples = Synth808.render(piece, sampleRate: rate)
            #expect(samples.allSatisfy { $0.isFinite && abs($0) <= 0.9 }, "\(piece)")
            #expect(samples.contains { abs($0) > 0.1 }, "\(piece)")
            #expect(abs(samples.last ?? 1) < 0.001, "\(piece)")
        }
    }

    @Test func hatsChokeInEveryKit() {
        for kit in DrumKit.allCases {
            for piece in DrumPiece.allCases {
                #expect(kit.ownID(piece).chokeGroup == (piece.isHat ? 1 : 0), "\(kit) \(piece)")
            }
        }
        #expect(SoundID("elec.hatClosed").chokeGroup == 1 && SoundID("elec.hatOpen").chokeGroup == 1)
        #expect(SoundID("elec.kick").chokeGroup == 0 && SoundID("user:kit.hatOpen").chokeGroup == 0)
    }

    @Test func thePreviewIsTheDrumsOnPadsInPadOrder() {
        var g = Groove()
        g.pads[0].sound = SoundID("perc.conga")
        g.pads[1].sound = .ride
        g.pads[1].volume = 0.4
        g.pads[2].sound = SoundID("elec.kick")
        g.pads[3].sound = .kick
        g.pads[4].sound = SoundID("user:kit.snare.wav")
        g.pads[5].sound = .ride
        let hits = g.kitPreview(in: .eightOhEight)
        #expect(hits.map(\.sound.rawValue) == ["808.ride", "808.kick", "808.ride"])
        #expect(hits.map(\.volume) == [0.4, g.pads[3].volume, g.pads[5].volume])
        #expect(g.usesKitDrum)
        for i in g.pads.indices { g.pads[i].sound = SoundID("perc.conga") }
        #expect(!g.usesKitDrum)
        #expect(g.kitPreview(in: .eightOhEight).map(\.sound.rawValue) == ["808.kick", "808.snare", "808.hatClosed"])
    }

    @Test func the808ClapIsPercussionAndEveryElectronicSoundIsOld() {
        let percussion = SoundCatalog.sounds(in: .percussion).map(\.id)
        let claps = percussion.firstIndex(of: SoundID("perc.clap"))
        #expect(claps.map { percussion[$0 + 1] } == .clap808)
        #expect(SoundID.clap808.rawValue == "808.clap")
        #expect(SoundID.clap808.name == "808 clap" && SoundID.clap808.shortName == "808 clap")
        #expect(!SoundID.clap808.isOldElectronic)

        // The clap it replaced: still there for what's saved with it, and no longer offered.
        let old = SoundID("elec.clap")
        #expect(old.name == "Electronic clap" && old.shortName == "E clap")
        #expect(old.isOldElectronic && old.info?.section == .electronic)
        #expect(!percussion.contains(old))
        #expect(SoundCatalog.sounds(in: .electronic).contains { $0.id == old })
        #expect(SoundCatalog.sounds(in: .electronic).allSatisfy { $0.id.isOldElectronic })
    }

    @Test(arguments: DrumKit.allCases)
    func the808ClapIsTheSameInEveryKit(_ kit: DrumKit) {
        #expect(SoundID.clap808.drumPiece == nil && SoundID.clap808.chokeGroup == 0)
        #expect(kit.sound(for: .clap808) == .clap808)
        #expect(!SoundCatalog.kitSounds.contains { $0.id == .clap808 })
        var g = Groove()
        g.kit = kit
        g.pads[1].sound = .clap808
        #expect(g.pattern().events.contains { $0.sound == .clap808 })
        #expect(!g.kitPreview(in: kit).contains { $0.sound == .clap808 })
    }

    @Test(arguments: [44_100.0, 48_000.0])
    func the808ClapRenders(_ rate: Double) throws {
        let source = try #require(SoundID.clap808.info?.source)
        let samples = try #require(SoundBank.decode(source, sampleRate: rate).first?.first)
        #expect(samples.count == Int(0.6 * rate))
        #expect(samples.allSatisfy { $0.isFinite && abs($0) <= 0.9 })
        #expect(samples.contains { abs($0) > 0.1 })
        #expect(abs(samples.last ?? 1) < 0.001)
    }

    /// The credits match the libraries the bundled samples.json says it was made from.
    @Test func theCreditsAreForWhatShips() throws {
        struct Manifest: Decodable {
            struct Source: Decodable { let url: String }
            let sources: [Source]
        }
        let url = try #require(Bundle.main.url(forResource: "samples", withExtension: "json"))
        let sources = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: url)).sources.map(\.url)
        let credited = SoundCredit.shipped.map(\.source.absoluteString)
        #expect(credited.count == sources.count)
        for source in sources { #expect(credited.contains { source.hasPrefix($0 + "/") }, "\(source)") }
    }

    /// A piece that's missing would silently play Tight's.
    @Test(arguments: DrumKit.allCases.filter { $0 != .eightOhEight })
    func aSampledKitHasEveryPieceWithItsFiles(_ kit: DrumKit) throws {
        struct Manifest: Decodable {
            struct Sound: Decodable {
                let id: String
                let layers: [[String]]
            }
            let sounds: [Sound]
        }
        let url = try #require(Bundle.main.url(forResource: "samples", withExtension: "json"))
        let sounds = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: url)).sounds
        for piece in DrumPiece.allCases {
            let id = "\(kit.rawValue).\(piece.rawValue)"
            let layers = sounds.first { $0.id == id }?.layers ?? []
            #expect(!layers.isEmpty && layers.allSatisfy { !$0.isEmpty }, "\(id)")
            for file in layers.joined() {
                #expect(Bundle.main.url(forResource: file, withExtension: nil) != nil, "\(file)")
            }
        }
    }

    @Test func theListHasEachDrumOnce() {
        #expect(SoundCatalog.sounds(in: .kit).map(\.id) == DrumPiece.allCases.map(\.id))
        #expect(SoundCatalog.builtIn.allSatisfy { $0.id.drumPiece == nil || $0.id.rawValue.hasPrefix("kit.") })
    }
}

@MainActor
struct KitSwitchTests {
    /// Lets the loads already asked for start, and the finished ones report.
    private func settle() async {
        for _ in 0..<20 { await Task.yield() }
    }

    @Test func theOldKitPlaysUntilTheNewOneIsLoaded() async {
        let kits = KitSwitch(.tight)
        var finish: CheckedContinuation<Void, Never>?
        var switched = 0
        kits.follow(.jazz, load: { await withCheckedContinuation { finish = $0 } }) { switched += 1 }
        await settle()
        #expect(kits.sounding == .tight && switched == 0)
        finish?.resume()
        await settle()
        #expect(kits.sounding == .jazz && switched == 1)
    }

    @Test func aLaterChoiceWins() async {
        let kits = KitSwitch(.tight)
        var finish: CheckedContinuation<Void, Never>?
        var switched = 0
        kits.follow(.jazz, load: { await withCheckedContinuation { finish = $0 } }) { switched += 1 }
        await settle()
        kits.follow(.eightOhEight, load: nil) { switched += 1 }
        #expect(kits.sounding == .eightOhEight)
        finish?.resume()
        await settle()
        #expect(kits.sounding == .eightOhEight && switched == 0)
    }

    @Test func waitingForAKitOutlastsALaterChoice() async {
        let kits = KitSwitch(.tight)
        var finish: [CheckedContinuation<Void, Never>] = []
        let load = { @MainActor in await withCheckedContinuation { finish.append($0) } }
        kits.follow(.jazz, load: load) {}
        var heard: DrumKit?
        let waiting = Task {
            await kits.settle()
            heard = kits.sounding
        }
        await settle()
        kits.follow(.bap, load: load) {}
        await settle()
        finish.first?.resume()
        await settle()
        #expect(heard == nil)
        finish.last?.resume()
        await waiting.value
        #expect(heard == .bap)
    }

    @Test func choosingTheSoundingKitAgainDropsTheLoad() async {
        let kits = KitSwitch(.tight)
        var finish: CheckedContinuation<Void, Never>?
        var switched = 0
        kits.follow(.jazz, load: { await withCheckedContinuation { finish = $0 } }) { switched += 1 }
        await settle()
        kits.follow(.tight, load: nil) { switched += 1 }
        finish?.resume()
        await settle()
        #expect(kits.sounding == .tight && switched == 0)
    }

    @Test func aLoadForTheSameKitAndSoundsCarriesOn() async throws {
        let kits = KitSwitch(.tight)
        var finish: [CheckedContinuation<Void, Never>] = []
        let load = { @MainActor in await withCheckedContinuation { finish.append($0) } }
        for _ in 0..<5 {
            kits.follow(.jazz, sounds: [.kick], load: load) {}
            await settle()
        }
        #expect(finish.count == 1)
        // A changed sound is loaded before the switch.
        kits.follow(.jazz, sounds: [.kick, .snare], load: load) {}
        await settle()
        try #require(finish.count == 2)
        finish[0].resume()
        await settle()
        #expect(kits.sounding == .tight)
        finish[1].resume()
        await settle()
        #expect(kits.sounding == .jazz)
    }

    @Test func aSoundLoadedAheadIsntDecodedAgain() {
        let bank = SoundBank(sampleRate: 48_000)
        let id = SoundID("808.snare")
        let source = bank.undecoded(id)
        #expect(source != nil)
        if let source { bank.insert(id, SoundBank.decode(source, sampleRate: 48_000)) }
        #expect(bank.undecoded(id) == nil && bank.isLoaded(id))
        let first = bank.resolve(id, velocity: .hard)
        #expect(first.slot == 1 && bank.table[1].count > 1_000)
    }
}
