import Foundation

/// A sound, by a name that stays the same from build to build, so it can be saved:
/// - the synthesized click sounds: "woodblockHigh", "beep", …
/// - the synthesized electronic kit: "elec.kick", …
/// - the drum kit: "kit.snare", …, played by the groove's kit (DrumKit), else by Tight
/// - a particular kit's drum: "jazz.snare", "808.kick", …, which patterns use and nothing saves
/// - percussion: "perc.cabasa", … (Samples/samples.json), and "808.clap", synthesized, which
///   is saved as itself and stays the same in every kit
/// - the user's own samples: "user:" and the file's path in Documents/Samples
///
/// Any pad or click voice can use any of them.
struct SoundID: RawRepresentable, Codable, Hashable, Identifiable, Sendable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    init(_ rawValue: String) { self.rawValue = rawValue }
    var id: String { rawValue }

    // Click sounds.
    static let woodblockHigh = SoundID(Synth.Kind.woodblockHigh)
    static let woodblock = SoundID(Synth.Kind.woodblock)
    static let beepHigh = SoundID(Synth.Kind.beepHigh)
    static let beep = SoundID(Synth.Kind.beep)
    static let rim = SoundID(Synth.Kind.rim)
    static let cowbell = SoundID(Synth.Kind.cowbell)
    static let hihat = SoundID(Synth.Kind.hihat)
    static let click = SoundID(Synth.Kind.click)

    // The drum kit.
    static let kick = SoundID("kit.kick")
    static let snare = SoundID("kit.snare")
    static let crossStick = SoundID("kit.crossStick")
    static let hatClosed = SoundID("kit.hatClosed")
    static let hatOpen = SoundID("kit.hatOpen")
    static let tomHigh = SoundID("kit.tomHigh")
    static let tomMid = SoundID("kit.tomMid")
    static let tomFloor = SoundID("kit.tomFloor")
    static let ride = SoundID("kit.ride")
    static let crash = SoundID("kit.crash")

    /// The 808's clap: percussion, not a drum of its kit.
    static let clap808 = SoundID("808.clap")

    init(_ kind: Synth.Kind) {
        rawValue = Synth.Kind.clickSounds.contains(kind) ? kind.rawValue : "elec." + kind.rawValue
    }

    static let userPrefix = "user:"

    /// A sample of the user's, by its path in Documents/Samples ("Pack/Snare 1.wav").
    static func user(_ path: String) -> SoundID { SoundID(userPrefix + path) }

    /// The path in Documents/Samples, for the user's own samples.
    var userPath: String? {
        rawValue.hasPrefix(Self.userPrefix) ? String(rawValue.dropFirst(Self.userPrefix.count)) : nil
    }

    /// The drum this is, in any kit ("kit.snare", "jazz.snare"); nil for other sounds.
    var drumPiece: DrumPiece? {
        let parts = rawValue.split(separator: ".", maxSplits: 1)
        guard parts.count == 2, parts[0] == "kit" || DrumKit(rawValue: String(parts[0])) != nil else { return nil }
        return DrumPiece(rawValue: String(parts[1]))
    }

    /// Hits in the same group cut each other off, as hi-hats do: closing the hats (a closed or
    /// pedal hit) stops an open one ringing, and a new open hit takes over from the last. 0 is
    /// none. Only the groove uses it; the click's sounds never choke.
    var chokeGroup: Int32 { drumPiece?.isHat == true || Self.electronicHats.contains(self) ? 1 : 0 }

    private static let electronicHats: Set<SoundID> = [SoundID(Synth.Kind.hatClosed), SoundID(Synth.Kind.hatOpen)]

    /// An electronic sound the 808 replaced: kept for what's saved with it, and no longer
    /// offered.
    var isOldElectronic: Bool { rawValue.hasPrefix("elec.") }

    var info: SoundInfo? { SoundCatalog.info(self) }
    var name: String { info?.name ?? "Missing sound" }
    /// For the groove grid's row labels.
    var shortName: String { info?.shortName ?? "Missing" }
}

struct SoundInfo: Identifiable, Sendable {
    enum Section: String, CaseIterable, Sendable {
        case kit, percussion, electronic, click, mine

        var title: String {
            switch self {
            case .kit: return "Drum kit"
            case .percussion: return "Percussion"
            case .electronic: return "Electronic"
            case .click: return "Click sounds"
            case .mine: return "My samples"
            }
        }
    }

    enum Source: Sendable {
        case synth(Synth.Kind)
        case synth808(DrumPiece)
        case clap808
        /// Velocity layers, soft to hard, each with takes the engine plays in turn.
        case files([[URL]])
        /// Mono samples already decoded, at `rate`: a count voice's words (CountWords.swift).
        case samples([Float], rate: Double)
    }

    let id: SoundID
    let name: String
    let shortName: String
    let section: Section
    /// For the user's samples: the folder they're in, under Documents/Samples ("" at the top).
    var folder = ""
    let source: Source
}

/// Every sound the app has, and the user's samples by their path.
enum SoundCatalog {
    /// The sounds there are: the click sounds, then the drum kit (its pieces once, playing
    /// Tight's) and percussion, with "808 clap" after the hand claps, then the old electronic
    /// sounds.
    static let builtIn: [SoundInfo] = {
        let clicks = Synth.Kind.clickSounds.map { k in
            SoundInfo(id: SoundID(k), name: k.name, shortName: k.shortName, section: .click, source: .synth(k))
        }
        let electronic = Synth.Kind.allCases.filter { !Synth.Kind.clickSounds.contains($0) }.map { k in
            SoundInfo(id: SoundID(k), name: k.name, shortName: k.shortName, section: .electronic, source: .synth(k))
        }
        var sounds = clicks + sampled()
        let clap = SoundInfo(id: .clap808, name: "808 clap", shortName: "808 clap", section: .percussion,
                             source: .clap808)
        let after = sounds.firstIndex { $0.id == SoundID("perc.clap") }.map { $0 + 1 } ?? sounds.endIndex
        sounds.insert(clap, at: after)
        return sounds + electronic
    }()

    /// Each other kit's drums, which a groove plays but no list offers.
    static let kitSounds: [SoundInfo] = DrumKit.allCases.filter { $0 != .tight }.flatMap { kit in
        DrumPiece.allCases.compactMap { piece -> SoundInfo? in
            guard let listed = builtIn.first(where: { $0.id == piece.id }) else { return nil }
            let id = kit.ownID(piece)
            let source: SoundInfo.Source? = kit == .eightOhEight ? .synth808(piece) : manifest[id]?.source
            return source.map {
                SoundInfo(id: id, name: listed.name, shortName: listed.shortName, section: .kit, source: $0)
            }
        }
    }

    private static let byID = Dictionary(uniqueKeysWithValues: (builtIn + kitSounds).map { ($0.id, $0) })

    static func info(_ id: SoundID) -> SoundInfo? {
        if let path = id.userPath { return userInfo(path) }
        return byID[id]
    }

    static func sounds(in section: SoundInfo.Section) -> [SoundInfo] { builtIn.filter { $0.section == section } }

    /// Whether samples.json, and so the app, has recordings under this id.
    static func isRecorded(_ id: SoundID) -> Bool { manifest[id] != nil }

    /// Documents/Samples: the user's own samples, imported or copied in with the Files app.
    static var samplesFolder: URL {
        URL.documentsDirectory.appending(path: "Samples", directoryHint: .isDirectory)
    }

    static func userInfo(_ path: String) -> SoundInfo {
        let url = samplesFolder.appending(path: path)
        let name = url.deletingPathExtension().lastPathComponent
        let folder = (path as NSString).deletingLastPathComponent
        return SoundInfo(id: .user(path), name: name, shortName: String(name.prefix(8)), section: .mine,
                         folder: folder, source: .files([[url]]))
    }

    /// The drum kit and percussion. A piece is offered as "kit.*", and sounds as Tight's where
    /// samples.json has Tight, else as the "kit.*" it has itself.
    private static func sampled() -> [SoundInfo] {
        let drums = DrumPiece.allCases.compactMap { piece -> SoundInfo? in
            guard let found = manifest[SoundID("tight." + piece.rawValue)] ?? manifest[piece.id] else { return nil }
            return SoundInfo(id: piece.id, name: found.name, shortName: found.shortName, section: .kit,
                             source: found.source)
        }
        let percussion = manifestOrder.compactMap { manifest[$0] }.filter { $0.section == .percussion }
        return drums + percussion
    }

    private static let manifestSounds = readManifest()
    private static let manifestOrder = manifestSounds.map(\.id)
    private static let manifest = Dictionary(uniqueKeysWithValues: manifestSounds.map { ($0.id, $0) })

    /// samples.json, written by tools/make_samples.py with the sample files.
    private static func readManifest() -> [SoundInfo] {
        struct Manifest: Decodable {
            struct Sound: Decodable {
                let id, name, short, section: String
                let layers: [[String]]
            }
            let sounds: [Sound]
        }
        guard let url = Bundle.main.url(forResource: "samples", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let manifest = try? JSONDecoder().decode(Manifest.self, from: data) else { return [] }
        return manifest.sounds.compactMap { s in
            let layers = s.layers.map { takes in
                takes.compactMap { Bundle.main.url(forResource: $0, withExtension: nil) }
            }
            guard !layers.isEmpty, layers.allSatisfy({ !$0.isEmpty }) else { return nil }
            return SoundInfo(id: SoundID(s.id), name: s.name, shortName: s.short,
                             section: SoundInfo.Section(rawValue: s.section) ?? .percussion, source: .files(layers))
        }
    }
}

extension String {
    /// As VoiceOver should say it: the 808 is "eight oh eight".
    var spoken: String { replacingOccurrences(of: "808", with: "eight oh eight") }
}
