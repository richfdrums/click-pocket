import Foundation
import Testing
@testable import ClickPocket

/// A stored (uncompressed) ZIP, as Stem Studio writes them.
private func zip(_ files: [(String, Data)], method: UInt16 = 0, flags: UInt16 = 0) -> Data {
    func le(_ v: Int, _ n: Int) -> Data { Data((0..<n).map { UInt8((v >> (8 * $0)) & 0xFF) }) }
    var out = Data(), central = Data()
    for (name, body) in files {
        let n = Data(name.utf8), offset = out.count
        out += le(0x0403_4b50, 4) + le(20, 2) + le(Int(flags), 2) + le(Int(method), 2) + le(0, 4) + le(0, 4)
        out += le(body.count, 4) + le(body.count, 4) + le(n.count, 2) + le(0, 2) + n + body
        central += le(0x0201_4b50, 4) + le(20, 2) + le(20, 2) + le(Int(flags), 2) + le(Int(method), 2) + le(0, 4) + le(0, 4)
        central += le(body.count, 4) + le(body.count, 4) + le(n.count, 2) + le(0, 2) + le(0, 2) + le(0, 2) + le(0, 2)
        central += le(0, 4) + le(offset, 4) + n
    }
    let dirOffset = out.count
    out += central
    out += le(0x0605_4b50, 4) + le(0, 2) + le(0, 2) + le(files.count, 2) + le(files.count, 2)
    out += le(central.count, 4) + le(dirOffset, 4) + le(0, 2)
    return out
}

/// drums.py's MIDI: type 0, `ppq` per beat, a bar of lead-in, velocity 100 + 3 dB.
private func midi(_ notes: [(beat: Double, note: UInt8, db: Double)], ppq: Int = 480) -> Data {
    func vlq(_ n: Int) -> [UInt8] {
        var out = [UInt8(n & 0x7F)], n = n >> 7
        while n > 0 { out.insert(UInt8(0x80 | (n & 0x7F)), at: 0); n >>= 7 }
        return out
    }
    var events: [(Int, [UInt8])] = [(0, [0xFF, 0x51, 0x03, 0x07, 0xA1, 0x20])]
    for n in notes {
        let tick = 4 * ppq + Int((n.beat * Double(ppq)).rounded())
        let vel = UInt8(min(127, max(15, Int(100 + 3 * n.db))))
        events.append((tick, [0x99, n.note, vel]))
        events.append((tick + ppq / 8, [0x89, n.note, 0]))
    }
    events.sort { $0.0 < $1.0 }
    var track: [UInt8] = [], last = 0
    for (t, data) in events { track += vlq(t - last) + data; last = t }
    track += [0x00, 0xFF, 0x2F, 0x00]
    func be(_ v: Int, _ n: Int) -> [UInt8] { (0..<n).reversed().map { UInt8((v >> (8 * $0)) & 0xFF) } }
    return Data([0x4D, 0x54, 0x68, 0x64] + be(6, 4) + be(0, 2) + be(1, 2) + be(ppq, 2) + [0x4D, 0x54, 0x72, 0x6B] + be(track.count, 4) + track)
}

/// A song of `bars` bars of `meter` beats at 120 BPM, downbeats on every bar line.
private func song(bars: Int, meter: Int = 4, hits: [StemStudioSong.Hit]?) -> StemStudioSong {
    let n = bars * meter
    return StemStudioSong(title: "Test", bpm: 120, beats: (0..<n).map { Double($0) * 0.5 },
                          downbeats: Array(stride(from: 0, to: n, by: meter)), sections: [], hits: hits)
}

/// A rock beat in every bar but `fill`, which has snare 16ths.
private func rock(bars: Int, fill: Int? = nil) -> [StemStudioSong.Hit] {
    var hits: [StemStudioSong.Hit] = []
    for bar in 0..<bars {
        let b = Double(bar * 4)
        if bar == fill {
            for k in 0..<16 { hits.append(.init(beat: b + Double(k) / 4, piece: .snare, db: -2)) }
            continue
        }
        for e in 0..<8 { hits.append(.init(beat: b + Double(e) / 2, piece: .hatClosed, db: e % 2 == 0 ? -2 : -8)) }
        hits += [.init(beat: b, piece: .kick, db: 0), .init(beat: b + 2, piece: .kick, db: 0),
                 .init(beat: b + 1, piece: .snare, db: 0), .init(beat: b + 3, piece: .snare, db: 0)]
    }
    return hits
}

struct ZipTests {
    @Test func readsStoredEntries() throws {
        let z = try ZipReader(data: zip([("manifest.json", Data("{}".utf8)), ("drums.json", Data("[1]".utf8))]))
        #expect(try z.read("manifest.json", limit: 100) == Data("{}".utf8))
        #expect(try z.read("drums.json", limit: 100) == Data("[1]".utf8))
        #expect(try z.read("missing.json", limit: 100) == nil)
        #expect(throws: ZipReader.Failure.self) { try z.read("manifest.json", limit: 1) }
    }

    @Test func refusesWhatTheFormatForbids() {
        #expect(throws: ZipReader.Failure.self) { try ZipReader(data: zip([("a", Data("x".utf8))], method: 8)) }
        #expect(throws: ZipReader.Failure.self) { try ZipReader(data: zip([("a", Data("x".utf8))], flags: 1)) }
        #expect(throws: ZipReader.Failure.self) { try ZipReader(data: zip([("../evil", Data("x".utf8))])) }
        #expect(throws: ZipReader.Failure.self) { try ZipReader(data: zip([("/abs", Data("x".utf8))])) }
        #expect(throws: ZipReader.Failure.self) { try ZipReader(data: zip([("a", Data()), ("a", Data())])) }
        #expect(throws: ZipReader.Failure.self) { try ZipReader(data: Data("not a zip at all, really".utf8)) }
    }

    @Test func aStemStudioFile() throws {
        let manifest = """
        {"format": "stemstudio-song", "version": 2, "song": {"title": "Groovy", "duration": 10,
         "analysis": {"bpm": 120, "beats": [0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5, 4], "downbeats": [0, 4, 8],
                      "sections": [{"start": 0, "end": 2, "label": "verse"}, {"start": 2, "end": 4, "label": "chorus"}]},
         "sections_edit": null, "future_field": 1},
         "audio": {}, "attachments": {"drums": "drums.json"}}
        """
        let drums = """
        {"model": "x", "hits": [{"t": 0, "piece": "kick", "db": 0}, {"t": 0.5, "piece": "snare", "db": -1},
         {"t": 0.25, "piece": "hh", "db": -3, "ring": -20}, {"t": 0.75, "piece": "hh", "db": -3, "ring": -2},
         {"t": 1.0, "piece": "toms", "db": -5, "hz": 100}, {"t": 1.25, "piece": "toms", "db": -5, "hz": 200}]}
        """
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).stemstudio")
        defer { try? FileManager.default.removeItem(at: url) }
        try zip([("manifest.json", Data(manifest.utf8)), ("audio/source.m4a", Data(count: 100)),
                 ("drums.json", Data(drums.utf8))]).write(to: url)
        let s = try StemStudioSong(file: url)
        #expect(s.title == "Groovy" && s.bpm == 120 && s.downbeats == [0, 4, 8])
        #expect(s.sections.map(\.name) == ["Verse", "Chorus"])
        #expect(s.hits?.map(\.piece) == [.kick, .hatClosed, .snare, .hatOpen, .tomFloor, .tomHigh])
        #expect(s.hits?.map(\.beat) == [0, 0.5, 1, 1.5, 2, 2.5])
    }

    @Test func refusesANewerVersion() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).stemstudio")
        defer { try? FileManager.default.removeItem(at: url) }
        try zip([("manifest.json", Data(#"{"format": "stemstudio-song", "version": 3, "song": {}}"#.utf8))]).write(to: url)
        #expect(throws: StemStudioImportError.self) { try StemStudioSong(file: url) }
    }
}

struct MIDIImportTests {
    @Test func readsStemStudiosDrumMIDI() throws {
        let hits = try StemStudioSong.hits(midi: midi([(0, 36, 0), (1, 38, -6), (1.5, 42, -10), (2, 46, -3), (-0.5, 49, 0), (3, 47, -4)]))
        #expect(hits.map(\.piece) == [.crash, .kick, .snare, .hatClosed, .hatOpen, .tomMid])
        #expect(hits.map(\.beat) == [-0.5, 0, 1, 1.5, 2, 3])
        #expect(hits.map(\.db) == [0, 0, -6, -10, -3, -4])
    }

    @Test func refusesGarbage() {
        #expect(throws: StemStudioImportError.self) { try StemStudioSong.hits(midi: Data("MThd nope".utf8)) }
    }
}

struct DrumImportTests {
    @Test func beatCoordinatesFollowTheBeatMap() {
        let beats = [1.0, 2.0, 2.5, 3.0]
        #expect(StemStudioSong.beatCoordinate(1.5, beats: beats) == 0.5)
        #expect(StemStudioSong.beatCoordinate(2.25, beats: beats) == 1.5)
        #expect(StemStudioSong.beatCoordinate(0.5, beats: beats) == -0.5)
        #expect(StemStudioSong.beatCoordinate(3.25, beats: beats) == 3.5)
    }

    @Test func barsFollowSteadyDownbeatsAndShrugOffAStray() {
        let four = DrumImport.barLines(beats: 32, downbeats: [0, 4, 8, 10, 12, 16, 20, 24, 28])
        #expect(four.meter == 4)
        #expect(four.bars.map(\.start) == [0, 4, 8, 12, 16, 20, 24, 28])
        let seven = DrumImport.barLines(beats: 35, downbeats: [0, 7, 14, 21, 28])
        #expect(seven.meter == 7)
    }

    @Test func theFeelAndResolution() {
        func feel(_ offsets: [Double]) -> (DrumImport.Feel, Int) {
            let hits = (0..<8).flatMap { b in offsets.map { StemStudioSong.Hit(beat: Double(b) + $0, piece: .hatClosed, db: 0) } }
            let (_, f, steps) = DrumImport.quantize(hits)
            return (f, steps)
        }
        #expect(feel([0, 0.5]) == (.straight, 2))
        #expect(feel([0, 0.25, 0.5, 0.75]) == (.straight, 4))
        #expect(feel([0, 2.0 / 3]) == (.swing8, 2))
        #expect(feel([0, 1.0 / 3, 0.5, 5.0 / 6]) == (.swing16, 4))
        #expect(feel([0, 1.0 / 3, 2.0 / 3]) == (.triplet, 3))
    }

    @Test func picksTheTypicalBarAndMakesItsGroove() throws {
        let d = DrumImport(song(bars: 8, hits: rock(bars: 8, fill: 7)))
        #expect(d.meter == Meter(4, 4) && d.bpm == 120 && d.feel == .straight && d.stepsPerPulse == 4)
        #expect(d.bars.count == 8)
        #expect(d.suggested == 0)
        #expect(d.bars[0].alike == 6 && d.bars[7].alike == 0)

        let setup = d.setup(bar: d.suggested, twoBars: false)
        #expect(setup.mode == .groove && setup.bpm == 120)
        let g = setup.groove
        #expect(g.isConsistent)
        #expect(g.pads.prefix(3).map(\.sound) == [.kick, .snare, .hatClosed])
        #expect((0..<16).filter { g.hit(pad: 0, step: $0) != nil } == [0, 8])
        #expect((0..<16).filter { g.hit(pad: 1, step: $0) != nil } == [4, 12])
        #expect(g.hit(pad: 2, step: 0) == .hard && g.hit(pad: 2, step: 2) == .medium)
        // The rest of the pads are the default percussion.
        #expect(g.pads[3...].allSatisfy { !$0.sound.rawValue.hasPrefix("kit.") })

        #expect(d.canPair(6))
        let two = d.setup(bar: 6, twoBars: true).groove
        try #require(two.bars == 2 && two.stepCount == 32)
        #expect(two.hit(pad: 1, step: 16 + 1) != nil)  // the fill's 16ths, in bar 2
    }

    @Test func noDrumsMakesAClick() {
        let d = DrumImport(song(bars: 4, meter: 3, hits: nil))
        #expect(!d.hasDrums && d.suggested == nil)
        let setup = d.setup(bar: nil, twoBars: false)
        #expect(setup.mode == .click && setup.click.meter == Meter(3, 4) && setup.bpm == 120)
    }

    @Test func swungImportsSetTheSwing() {
        var hits: [StemStudioSong.Hit] = []
        for b in 0..<16 { for o in [0, 2.0 / 3] { hits.append(.init(beat: Double(b) + o, piece: .ride, db: 0)) } }
        let d = DrumImport(song(bars: 4, hits: hits))
        let g = d.setup(bar: d.suggested, twoBars: false).groove
        #expect(d.feel == .swing8 && g.stepsPerPulse == 2 && abs(g.swing - 2.0 / 3) < 1e-9)
        #expect((0..<8).allSatisfy { g.hit(pad: 0, step: $0) != nil })
    }
}
