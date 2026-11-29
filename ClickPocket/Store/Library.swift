import Foundation
import Observation

/// The saved presets, and the setup in use, as JSON in Documents/Library (which the Files app
/// shows, so it can be backed up or copied to another device):
/// - presets.json: every preset
/// - current.json: the setup in use and the preset it came from, saved as it changes
@MainActor
@Observable
final class Library {
    struct Current: Codable {
        var setup: Setup
        var presetID: UUID?
    }

    private struct File: Codable {
        var version = 1
        var presets: [Preset]
    }

    /// By name.
    private(set) var presets: [Preset] = []
    /// Set when presets.json couldn't be read, so it isn't overwritten.
    private(set) var loadError: String?

    private let folder: URL
    private var presetsFile: URL { folder.appending(path: "presets.json") }
    private var currentFile: URL { folder.appending(path: "current.json") }

    init(folder: URL = URL.documentsDirectory.appending(path: "Library", directoryHint: .isDirectory)) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        loadPresets()
    }

    func preset(_ id: UUID?) -> Preset? { presets.first { $0.id == id } }

    @discardableResult
    func add(_ name: String, setup: Setup) -> Preset {
        let preset = Preset(name: Self.clean(name), setup: setup)
        presets.append(preset)
        savePresets()
        return preset
    }

    func update(_ id: UUID, setup: Setup) {
        guard let i = presets.firstIndex(where: { $0.id == id }) else { return }
        presets[i].setup = setup
        presets[i].modified = Date()
        savePresets()
    }

    func rename(_ id: UUID, to name: String) {
        guard let i = presets.firstIndex(where: { $0.id == id }) else { return }
        presets[i].name = Self.clean(name)
        savePresets()
    }

    @discardableResult
    func duplicate(_ id: UUID) -> Preset? {
        guard let p = preset(id) else { return nil }
        return add(p.name + " copy", setup: p.setup)
    }

    func delete(_ id: UUID) {
        presets.removeAll { $0.id == id }
        savePresets()
    }

    /// A name that isn't taken yet: "Name", else "Name 2", "Name 3", …
    func freeName(_ base: String) -> String {
        let base = Self.clean(base)
        let taken = Set(presets.map { $0.name.lowercased() })
        if !taken.contains(base.lowercased()) { return base }
        var n = 2
        while taken.contains("\(base) \(n)".lowercased()) { n += 1 }
        return "\(base) \(n)"
    }

    func loadCurrent() -> Current? {
        guard let data = try? Data(contentsOf: currentFile),
              var current = try? JSONDecoder.library.decode(Current.self, from: data) else { return nil }
        current.setup = current.setup.checked()
        if preset(current.presetID) == nil { current.presetID = nil }
        return current
    }

    func saveCurrent(_ current: Current) {
        write(current, to: currentFile)
    }

    private func loadPresets() {
        guard FileManager.default.fileExists(atPath: presetsFile.path(percentEncoded: false)) else { return }
        do {
            let file = try JSONDecoder.library.decode(File.self, from: Data(contentsOf: presetsFile))
            presets = file.presets.map { var p = $0; p.setup = p.setup.checked(); return p }
            sort()
        } catch {
            loadError = "Your presets couldn't be read (\(error.localizedDescription)). They're kept in Library/presets.json, and nothing will be saved over them."
        }
    }

    private func savePresets() {
        sort()
        guard loadError == nil else { return }
        write(File(presets: presets), to: presetsFile)
    }

    private func sort() {
        presets.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func write<T: Encodable>(_ value: T, to url: URL) {
        guard let data = try? JSONEncoder.library.encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private static func clean(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled" : String(trimmed.prefix(60))
    }
}

extension JSONEncoder {
    static var library: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }
}

extension JSONDecoder {
    static var library: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
