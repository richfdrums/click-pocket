import Foundation

/// A song from Stem Studio, as much as the import needs: its title and tempo, its beat map and
/// sections, and its drum transcription when it has one. From a .stemstudio file
/// (`StemStudioSong(file:)`) or a Stem Studio server (`StemStudioServer`).
struct StemStudioSong {
    /// A drum hit: which piece, where (a fractional index into `beats`: 3.5 is halfway
    /// between the fourth and fifth beats), and how loud, in dB against the song's loudest
    /// snare hits (Stem Studio's `db`; 0 is loud, -20 a ghost).
    struct Hit: Equatable {
        var beat: Double
        var piece: Piece
        var db: Double
    }

    /// Stem Studio's drum notes (drums.py's GM names: bd, sn, hh, hho, cymr, cymc, and its toms
    /// split three ways by pitch).
    enum Piece: Int, CaseIterable, Comparable {
        case kick, snare, hatClosed, hatOpen, ride, crash, tomHigh, tomMid, tomFloor

        static func < (a: Piece, b: Piece) -> Bool { a.rawValue < b.rawValue }

        /// The sampled kit's sound for it.
        var sound: SoundID {
            switch self {
            case .kick: .kick
            case .snare: .snare
            case .hatClosed: .hatClosed
            case .hatOpen: .hatOpen
            case .ride: .ride
            case .crash: .crash
            case .tomHigh: .tomHigh
            case .tomMid: .tomMid
            case .tomFloor: .tomFloor
            }
        }

        /// General MIDI drum notes, as drums.py writes them.
        init?(midiNote: Int) {
            switch midiNote {
            case 35, 36: self = .kick
            case 37, 38, 40: self = .snare
            case 42, 44: self = .hatClosed
            case 46: self = .hatOpen
            case 51, 53, 59: self = .ride
            case 49, 52, 55, 57: self = .crash
            case 48, 50: self = .tomHigh
            case 45, 47: self = .tomMid
            case 41, 43: self = .tomFloor
            default: return nil
            }
        }
    }

    struct Section: Equatable {
        var start: Double  // seconds
        var name: String
    }

    var title: String
    var bpm: Double?
    /// Beat times in seconds.
    var beats: [Double]
    /// Indices into `beats`.
    var downbeats: [Int]
    var sections: [Section]
    /// Nil when the song's drums haven't been transcribed.
    var hits: [Hit]?
}

// MARK: The JSON Stem Studio writes (manifest.json's song, or the server's /api/songs/{id})

struct StemStudioMeta: Decodable {
    struct Analysis: Decodable {
        let bpm: Double?
        let beats: [Double]?
        let downbeats: [Int]?
        let sections: [Section]?
    }

    struct Section: Decodable {
        let start: Double
        let label: String

        init(start: Double, label: String) {
            self.start = start
            self.label = label
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            start = try c.decode(Double.self, forKey: .start)
            label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        }

        enum CodingKeys: String, CodingKey { case start, label }
    }

    let title: String?
    let analysis: Analysis?
    let sectionsEdit: [Section]?

    enum CodingKeys: String, CodingKey { case title, analysis, sectionsEdit = "sections_edit" }

    /// The song, with the beat map checked (ordered, downbeats in range).
    func song(hits: (_ beats: [Double]) throws -> [StemStudioSong.Hit]?) throws -> StemStudioSong {
        let beats = analysis?.beats ?? []
        guard beats.count >= 2 else { throw StemStudioImportError.noBeats }
        guard zip(beats, beats.dropFirst()).allSatisfy({ $0 < $1 }), beats.allSatisfy(\.isFinite) else {
            throw StemStudioImportError.damaged("its beats are out of order")
        }
        let downbeats = (analysis?.downbeats ?? []).filter { (0..<beats.count).contains($0) }
        return StemStudioSong(title: title?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? "Untitled",
                              bpm: analysis?.bpm.flatMap { $0.isFinite && $0 > 0 ? $0 : nil },
                              beats: beats, downbeats: downbeats.sorted(),
                              sections: Self.named(sectionsEdit ?? analysis?.sections ?? []),
                              hits: try hits(beats))
    }

    /// Display names as Stem Studio's player shows them (chart.py's _section_names): known
    /// labels capitalised and numbered when they repeat ("Verse 2"), custom labels as they are.
    static func named(_ sections: [Section]) -> [StemStudioSong.Section] {
        let known = ["intro": "Intro", "verse": "Verse", "chorus": "Chorus", "bridge": "Bridge",
                     "inst": "Instrumental", "solo": "Solo", "break": "Break", "outro": "Outro"]
        var total: [String: Int] = [:]
        for s in sections where known[s.label] != nil { total[s.label, default: 0] += 1 }
        var seen: [String: Int] = [:]
        return sections.sorted { $0.start < $1.start }.compactMap { s in
            guard let base = known[s.label] else {
                return s.label == "song" || s.label.isEmpty ? nil : .init(start: s.start, name: s.label)
            }
            seen[s.label, default: 0] += 1
            return .init(start: s.start, name: (total[s.label] ?? 0) > 1 ? "\(base) \(seen[s.label]!)" : base)
        }
    }
}

enum StemStudioImportError: LocalizedError {
    case notStemStudio, version(Int), noBeats, damaged(String)

    var errorDescription: String? {
        switch self {
        case .notStemStudio: "That isn't a Stem Studio song file."
        case .version(let v): "That Stem Studio file is version \(v), newer than this app reads. Update ClickPocket."
        case .noBeats: "That song hasn't been analyzed in Stem Studio yet (it has no beat map)."
        case .damaged(let why): "That Stem Studio song can't be read: \(why)."
        }
    }
}

// MARK: .stemstudio files

extension StemStudioSong {
    private struct Manifest: Decodable {
        let format: String
        let version: Int
        let song: StemStudioMeta
        let attachments: [String: String]?
    }

    private struct DrumsFile: Decodable {
        struct Hit: Decodable {
            let t: Double
            let piece: String
            let db: Double
            let ring: Double?
            let hz: Double?
        }
        let hits: [Hit]
    }

    /// Reads manifest.json and drums.json, and nothing else (the audio stays in the archive).
    init(file url: URL) throws {
        let zip = try ZipReader(url: url)
        guard let manifestData = try zip.read("manifest.json", limit: 16 << 20) else { throw StemStudioImportError.notStemStudio }
        let manifest: Manifest
        do {
            manifest = try JSONDecoder().decode(Manifest.self, from: manifestData)
        } catch {
            throw StemStudioImportError.damaged("its manifest isn't what Stem Studio writes")
        }
        guard manifest.format == "stemstudio-song" else { throw StemStudioImportError.notStemStudio }
        guard (1...2).contains(manifest.version) else { throw StemStudioImportError.version(manifest.version) }
        self = try manifest.song.song { beats in
            guard let name = manifest.attachments?["drums"], name == "drums.json",
                  let data = try zip.read(name, limit: 64 << 20) else { return nil }
            guard let drums = try? JSONDecoder().decode(DrumsFile.self, from: data) else {
                throw StemStudioImportError.damaged("its drum transcription isn't what Stem Studio writes")
            }
            return Self.hits(drums.hits.map { ($0.t, $0.piece, $0.db, $0.ring, $0.hz) }, beats: beats)
        }
    }

    /// drums.json's hits (seconds, DrumSep's six pieces) as hits on the beat map, with hats
    /// open or closed and toms split by pitch, as drums.py names them for its MIDI and charts.
    static func hits(_ raw: [(t: Double, piece: String, db: Double, ring: Double?, hz: Double?)], beats: [Double]) -> [Hit] {
        let tomHz = raw.filter { $0.piece == "toms" }.compactMap(\.hz).filter { $0 > 0 }
        let tom = TomNamer(tomHz)
        return raw.compactMap { h in
            guard h.t.isFinite, h.db.isFinite else { return nil }
            let piece: Piece
            switch h.piece {
            case "kick": piece = .kick
            case "snare": piece = .snare
            case "hh": piece = (h.ring ?? -99) > -10 && h.db >= -12 ? .hatOpen : .hatClosed
            case "ride": piece = .ride
            case "crash": piece = .crash
            case "toms": piece = tom.piece(h.hz)
            default: return nil
            }
            return Hit(beat: beatCoordinate(h.t, beats: beats), piece: piece, db: h.db)
        }
        .sorted { $0.beat < $1.beat }
    }

    /// The fractional beat index of time `t`, extrapolating past either end (drums.py's
    /// beat_coord).
    static func beatCoordinate(_ t: Double, beats: [Double]) -> Double {
        let n = beats.count
        if t <= beats[0] { return (t - beats[0]) / (beats[1] - beats[0]) }
        if t >= beats[n - 1] { return Double(n - 1) + (t - beats[n - 1]) / (beats[n - 1] - beats[n - 2]) }
        var lo = 0, hi = n - 1  // the last beat at or before t
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if beats[mid] <= t { lo = mid } else { hi = mid }
        }
        return Double(lo) + (t - beats[lo]) / (beats[lo + 1] - beats[lo])
    }

    /// DrumSep's toms come as one stem: split into up to three drums by pitch, as drums.py's
    /// _tom_namer does (a 1-D k-means on log pitch, centres within 15% merged).
    struct TomNamer {
        private var centres: [Double] = []
        private var names: [Piece] = [.tomMid]

        init(_ hz: [Double]) {
            guard !hz.isEmpty else { return }
            let lo = hz.map { log($0) }.sorted()
            func percentile(_ p: Double) -> Double {
                let x = p * Double(lo.count - 1)
                let i = Int(x), f = x - Double(i)
                return i + 1 < lo.count ? lo[i] * (1 - f) + lo[i + 1] * f : lo[i]
            }
            var c = [percentile(0.15), percentile(0.5), percentile(0.85)]
            for _ in 0..<20 {
                var sums = [0.0, 0.0, 0.0], counts = [0, 0, 0]
                for x in lo {
                    let k = (0..<3).min { abs(x - c[$0]) < abs(x - c[$1]) }!
                    sums[k] += x
                    counts[k] += 1
                }
                c = (0..<3).map { counts[$0] > 0 ? sums[$0] / Double(counts[$0]) : c[$0] }
            }
            for x in c.map({ exp($0) }).sorted() where centres.isEmpty || x / centres.last! > 1.15 {
                centres.append(x)
            }
            names = [1: [.tomMid], 2: [.tomFloor, .tomHigh], 3: [.tomFloor, .tomMid, .tomHigh]][centres.count] ?? [.tomMid]
        }

        func piece(_ hz: Double?) -> Piece {
            guard let hz, hz > 0, !centres.isEmpty else { return names[names.count / 2] }
            let k = centres.indices.min { abs(log(hz / centres[$0])) < abs(log(hz / centres[$1])) }!
            return names[k]
        }
    }
}

// MARK: drums.mid, from a Stem Studio server

extension StemStudioSong {
    /// drums.py's MIDI: type 0, one tick grid of `ppq` per beat over a per-beat tempo map,
    /// with one bar (4 beats) of lead-in, so a note's tick is its place on the beat map.
    /// Velocity is 100 + 3 dB, clamped.
    static func hits(midi data: Data) throws -> [Hit] {
        let bad = StemStudioImportError.damaged("its drum MIDI isn't what Stem Studio writes")
        let b = [UInt8](data)
        func u32(_ i: Int) -> Int { Int(b[i]) << 24 | Int(b[i + 1]) << 16 | Int(b[i + 2]) << 8 | Int(b[i + 3]) }
        guard b.count >= 14, b[0...3] == [0x4D, 0x54, 0x68, 0x64] else { throw bad }  // MThd
        let ppq = Int(b[12]) << 8 | Int(b[13])
        guard ppq > 0, ppq < 0x8000 else { throw bad }
        var p = 8 + u32(4)
        var hits: [Hit] = []
        while p + 8 <= b.count {
            let length = u32(p + 4)
            let isTrack = b[p...p + 3] == [0x4D, 0x54, 0x72, 0x6B]  // MTrk
            var i = p + 8
            let end = min(b.count, i + length)
            p = i + length
            guard isTrack else { continue }
            var tick = 0, status: UInt8 = 0
            func vlq() throws -> Int {
                var v = 0
                for _ in 0..<4 {
                    guard i < end else { throw bad }
                    let c = b[i]; i += 1
                    v = v << 7 | Int(c & 0x7F)
                    if c & 0x80 == 0 { return v }
                }
                throw bad
            }
            while i < end {
                tick += try vlq()
                guard i < end else { throw bad }
                if b[i] & 0x80 != 0 { status = b[i]; i += 1 }
                switch status {
                case 0xFF:  // meta: type, length, data
                    guard i < end else { throw bad }
                    i += 1
                    i += try vlq()
                case 0xF0, 0xF7:
                    i += try vlq()
                default:
                    let kind = status & 0xF0
                    let size = kind == 0xC0 || kind == 0xD0 ? 1 : 2
                    guard i + size <= end else { throw bad }
                    if kind == 0x90, b[i + 1] > 0, let piece = Piece(midiNote: Int(b[i])) {
                        let beat = Double(tick - 4 * ppq) / Double(ppq)
                        hits.append(Hit(beat: beat, piece: piece, db: (Double(b[i + 1]) - 100) / 3))
                    }
                    i += size
                }
            }
        }
        return hits.sorted { $0.beat < $1.beat }
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
