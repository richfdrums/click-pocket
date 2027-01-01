import Foundation
import Observation

/// One song of a setlist: what the drummer counts in. It lives in its setlist and is not a preset.
struct Song: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var bpm: Int
    var beats = 4

    static let beatRange = 2...8
    static let defaultBeats = 4
    static let nameLength = 60

    /// A plain click for the stage: beat 1 in the accent sound, the others in the beat sound, each at
    /// its volume. No subdivision, and no gap click (the stage turns that off).
    ///
    /// With a voice's `words` it counts instead: each beat is its word ("one", "two", ...), all at the
    /// beat's volume, with no accent on "one". A word is started ahead of its beat by how long it takes
    /// to be heard to start (`CountWords`), so that moment falls on the beat; "one" can't start before
    /// Play, so it starts on beat 1. The words cut each other off, in a choke group of their own.
    func pattern(accent: ClickVoice, beat: ClickVoice, words: CountWordSet? = nil) -> Pattern {
        if let words, words.words.count >= beats {
            let events = (0..<beats).map { i -> Pattern.Event in
                let word = words.words[i]
                let lead = min(word.heardAt * Double(bpm) / 60, CountWords.mostLead)
                return Pattern.Event(offset: max(0, Double(i) - lead), sound: word.sound, gain: Float(beat.volume),
                                     choke: CountWords.chokeGroup)
            }
            return Pattern(length: Double(beats), events: events)
        }
        let events = (0..<beats).map { i -> Pattern.Event in
            let voice = i == 0 ? accent : beat
            return Pattern.Event(offset: Double(i), sound: voice.sound, gain: Float(voice.volume))
        }
        return Pattern(length: Double(beats), events: events)
    }

    /// With the tempo and count brought into range, as for a song read from a file.
    func checked() -> Song {
        var s = self
        s.bpm = min(max(bpm, AppModel.tempoRange.lowerBound), AppModel.tempoRange.upperBound)
        s.beats = min(max(beats, Self.beatRange.lowerBound), Self.beatRange.upperBound)
        s.name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.nameLength))
        return s
    }

    /// "112 BPM" or "112 BPM, 3 beats", as VoiceOver says it.
    var spoken: String { beats == Self.defaultBeats ? "\(bpm) BPM" : "\(bpm) BPM, \(beats) beats" }
}

struct Setlist: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var songs: [Song] = []
    var modified = Date()
}

/// A save that didn't work: the setlist it was for and why.
struct SaveFailure: Equatable {
    var name: String
    var reason: String
    /// Whether the alert has been dismissed (the "Not saved" row stays until a save works).
    var acknowledged = false
}

/// The setlists, as JSON in Documents/Library/setlists.json beside the presets (which the Files app
/// shows). They're in a file of their own, so presets.json and current.json are as they were.
///
/// A file that can't be read is never written over. A write that fails is told, and kept in memory
/// to be tried again.
@MainActor
@Observable
final class SetlistStore {
    static let version = 1

    private struct File: Codable {
        var version = SetlistStore.version
        var setlists: [Setlist]
    }

    /// By name.
    private(set) var setlists: [Setlist] = []
    /// Set when setlists.json couldn't be read, so it isn't overwritten.
    private(set) var loadError: String?
    /// Set while what's on screen is not what's in the file.
    private(set) var saveFailure: SaveFailure?

    @ObservationIgnored private let file: URL
    @ObservationIgnored private let writer: (Data, URL) throws -> Void

    /// Tests pass a `writer` that fails.
    init(folder: URL = URL.documentsDirectory.appending(path: "Library", directoryHint: .isDirectory),
         writer: @escaping (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) }) {
        file = folder.appending(path: "setlists.json")
        self.writer = writer
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        load()
    }

    /// Whether setlists can be changed: not while the file couldn't be read.
    var canEdit: Bool { loadError == nil }

    func setlist(_ id: UUID?) -> Setlist? { setlists.first { $0.id == id } }

    // MARK: Setlists

    @discardableResult
    func add(_ name: String) -> Setlist? {
        guard canEdit else { return nil }
        let setlist = Setlist(name: Self.clean(name))
        setlists.append(setlist)
        save(changed: setlist.id)
        return setlist
    }

    func rename(_ id: UUID, to name: String) {
        change(id) { $0.name = Self.clean(name) }
    }

    @discardableResult
    func duplicate(_ id: UUID) -> Setlist? {
        guard canEdit, let original = setlist(id) else { return nil }
        var copy = Setlist(name: freeName(original.name), songs: original.songs.map { var s = $0; s.id = UUID(); return s })
        copy.modified = Date()
        setlists.append(copy)
        save(changed: copy.id)
        return copy
    }

    func delete(_ id: UUID) {
        guard canEdit, let gone = setlist(id) else { return }
        setlists.removeAll { $0.id == id }
        save(changed: nil, named: gone.name)
    }

    /// A name that isn't taken yet: "Name", else "Name 2", "Name 3", …
    func freeName(_ base: String) -> String {
        let base = Self.clean(base)
        let taken = Set(setlists.map { $0.name.lowercased() })
        if !taken.contains(base.lowercased()) { return base }
        var n = 2
        while taken.contains("\(base) \(n)".lowercased()) { n += 1 }
        return "\(base) \(n)"
    }

    // MARK: Songs

    /// Adds a song at the end. A blank name becomes "Song 3", by its place.
    @discardableResult
    func addSong(to id: UUID, name: String, bpm: Int, beats: Int = Song.defaultBeats) -> Song? {
        guard canEdit, let list = setlist(id) else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let song = Song(name: trimmed.isEmpty ? "Song \(list.songs.count + 1)" : trimmed, bpm: bpm, beats: beats).checked()
        change(id) { $0.songs.append(song) }
        return song
    }

    /// Replaces a song's name, tempo and count, keeping its place.
    func updateSong(in id: UUID, song: Song) {
        change(id) { list in
            guard let i = list.songs.firstIndex(where: { $0.id == song.id }) else { return }
            var new = song.checked()
            if new.name.isEmpty { new.name = "Song \(i + 1)" }
            list.songs[i] = new
        }
    }

    /// As `List`'s onMove does.
    func moveSongs(in id: UUID, from source: IndexSet, to destination: Int) {
        change(id) { $0.songs.move(fromOffsets: source, toOffset: destination) }
    }

    func deleteSongs(in id: UUID, at offsets: IndexSet) {
        change(id) { $0.songs.remove(atOffsets: offsets) }
    }

    // MARK: Files

    /// Writes again what's on screen, after a save failed. It does nothing when nothing failed.
    func retry() {
        guard let failure = saveFailure else { return }
        write(named: failure.name)
    }

    /// The failure's alert has been shown.
    func acknowledgeFailure() {
        saveFailure?.acknowledged = true
    }

    private func change(_ id: UUID, _ body: (inout Setlist) -> Void) {
        guard canEdit, let i = setlists.firstIndex(where: { $0.id == id }) else { return }
        let before = setlists[i]
        body(&setlists[i])
        guard setlists[i] != before else { return }
        setlists[i].modified = Date()
        save(changed: id)
    }

    private func save(changed id: UUID?, named gone: String? = nil) {
        setlists.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        write(named: setlist(id)?.name ?? gone ?? "your setlists")
    }

    private func write(named name: String) {
        guard canEdit else { return }
        do {
            let data = try JSONEncoder.library.encode(File(setlists: setlists))
            try writer(data, file)
            saveFailure = nil
        } catch {
            saveFailure = SaveFailure(name: name, reason: error.localizedDescription)
        }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else { return }
        do {
            let loaded = try JSONDecoder.library.decode(File.self, from: Data(contentsOf: file))
            guard loaded.version <= Self.version else {
                throw CocoaError(.fileReadCorruptFile, userInfo: [NSLocalizedDescriptionKey: "it was saved by a newer version of the app"])
            }
            setlists = loaded.setlists.map { list in
                var list = list
                list.name = Self.clean(list.name)
                list.songs = list.songs.enumerated().map { i, song in
                    var s = song.checked()
                    if s.name.isEmpty { s.name = "Song \(i + 1)" }
                    return s
                }
                return list
            }
            setlists.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        } catch {
            loadError = "Your setlists couldn't be read (\(error.localizedDescription)). They're kept in Library/setlists.json, and nothing will be saved over them."
        }
    }

    private static func clean(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled" : String(trimmed.prefix(60))
    }
}
