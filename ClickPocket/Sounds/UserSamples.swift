import AVFoundation
import Observation

/// The user's own samples: audio files in Documents/Samples, imported in the app or copied in
/// with the Files app (the folder shows there as On My iPhone › ClickPocket › Samples). A
/// folder of them is a pack: it keeps its name and its own folders. They're kept on the phone,
/// never in the repo, so they can be paid packs.
@MainActor
@Observable
final class UserSamples {
    struct ImportResult {
        var added = 0
        var skipped: [String] = []
    }

    static let extensions: Set<String> = ["wav", "wave", "aif", "aiff", "aifc", "caf", "mp3", "m4a", "aac", "flac"]

    /// Sorted by folder, then name.
    private(set) var sounds: [SoundInfo] = []

    private var folder: URL { SoundCatalog.samplesFolder }

    init() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        refresh()
    }

    /// Looks for files added or removed with the Files app.
    func refresh() {
        let found = audioFiles(in: folder).map { SoundCatalog.userInfo(relativePath(of: $0, in: folder)) }
        sounds = found.sorted { (a: SoundInfo, b: SoundInfo) -> Bool in
            let byFolder = a.folder.localizedStandardCompare(b.folder)
            if byFolder != .orderedSame { return byFolder == .orderedAscending }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    /// Copies in audio files, and every audio file in the folders given (each as a pack, by the
    /// folder's name). Single files go in "Imported". Files that aren't audio are skipped.
    func importItems(_ urls: [URL]) -> ImportResult {
        var result = ImportResult()
        let fm = FileManager.default
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let isFolder = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            let pairs: [(from: URL, to: URL)]
            if isFolder {
                let pack = folder.appending(path: url.lastPathComponent, directoryHint: .isDirectory)
                pairs = audioFiles(in: url).map { ($0, pack.appending(path: relativePath(of: $0, in: url))) }
                if pairs.isEmpty { result.skipped.append(url.lastPathComponent) }
            } else if Self.extensions.contains(url.pathExtension.lowercased()) {
                pairs = [(url, folder.appending(path: "Imported", directoryHint: .isDirectory).appending(path: url.lastPathComponent))]
            } else {
                result.skipped.append(url.lastPathComponent)
                continue
            }
            for (from, to) in pairs {
                guard Self.isAudio(from) else {
                    result.skipped.append(from.lastPathComponent)
                    continue
                }
                do {
                    try fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if fm.fileExists(atPath: to.path(percentEncoded: false)) { try fm.removeItem(at: to) }
                    try fm.copyItem(at: from, to: to)
                    result.added += 1
                } catch {
                    result.skipped.append(from.lastPathComponent)
                }
            }
        }
        refresh()
        return result
    }

    func delete(_ sound: SoundID) {
        guard let path = sound.userPath else { return }
        try? FileManager.default.removeItem(at: folder.appending(path: path))
        refresh()
    }

    private static func isAudio(_ url: URL) -> Bool {
        guard let file = try? AVAudioFile(forReading: url) else { return false }
        return file.length > 0
    }

    private func audioFiles(in root: URL) -> [URL] {
        guard let walk = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey],
                                                        options: [.skipsHiddenFiles]) else { return [] }
        return walk.compactMap { $0 as? URL }.filter { Self.extensions.contains($0.pathExtension.lowercased()) }
    }

    /// `url`'s path under `root`: "Pack/Snares/Snare 1.wav".
    private func relativePath(of url: URL, in root: URL) -> String {
        let base = root.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        let parts = url.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        guard parts.starts(with: base) else { return url.lastPathComponent }
        return parts.dropFirst(base.count).joined(separator: "/")
    }
}
