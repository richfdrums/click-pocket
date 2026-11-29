import Foundation
import Network
import Observation

/// Finds Stem Studio servers on the network: they announce themselves as `_stemstudio._tcp`
/// (Stem Studio's bonjour.py). The same as Stem Studio's own Apple apps do (Discovery.swift).
@MainActor
@Observable
final class StemStudioFinder {
    struct Found: Identifiable, Hashable {
        let name: String  // the computer's name
        let endpoint: NWEndpoint
        var id: String { name }
    }

    private(set) var found: [Found] = []
    private(set) var failed: String?
    private var browser: NWBrowser?

    func start() {
        guard browser == nil else { return }
        let browser = NWBrowser(for: .bonjour(type: "_stemstudio._tcp", domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            let list = results.compactMap { result -> Found? in
                guard case let .service(name, _, _, _) = result.endpoint else { return nil }
                return Found(name: name, endpoint: result.endpoint)
            }
            Task { @MainActor in self?.found = list.sorted { $0.name < $1.name } }
        }
        browser.stateUpdateHandler = { [weak self] state in
            if case .failed(let error) = state {
                Task { @MainActor in self?.failed = error.localizedDescription }
            }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    func stop() {
        browser?.cancel()
        browser = nil
    }

    /// The http address of an announced server: connect once and read where we got to (IPv4,
    /// so the URL needs no scoped IPv6 address).
    nonisolated static func resolve(_ endpoint: NWEndpoint) async throws -> URL {
        let parameters = NWParameters.tcp
        if let ip = parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options {
            ip.version = .v4
        }
        let connection = NWConnection(to: endpoint, using: parameters)
        let once = Once()
        return try await withCheckedThrowingContinuation { continuation in
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if case let .hostPort(host, port)? = connection.currentPath?.remoteEndpoint,
                       case let .ipv4(address) = host,
                       let url = URL(string: "http://\(address.debugDescription.split(separator: "%")[0]):\(port.rawValue)") {
                        once.run { continuation.resume(returning: url) }
                    } else {
                        once.run { continuation.resume(throwing: URLError(.cannotFindHost)) }
                    }
                    connection.cancel()
                case .failed(let error), .waiting(let error):
                    once.run { continuation.resume(throwing: error) }
                    connection.cancel()
                case .cancelled:
                    once.run { continuation.resume(throwing: URLError(.timedOut)) }
                default:
                    break
                }
            }
            connection.start(queue: .global())
            DispatchQueue.global().asyncAfter(deadline: .now() + 5) { connection.cancel() }
        }
    }
}

/// Runs its closure the first time only (a continuation must be resumed exactly once).
private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false

    func run(_ body: () -> Void) {
        lock.lock()
        let first = !done
        done = true
        lock.unlock()
        if first { body() }
    }
}

/// A Stem Studio server's API, for what the import reads: the song list, a song, and its
/// drum transcription as MIDI. Plain http on the local network.
struct StemStudioServer: Hashable {
    let base: URL

    /// A song in the list.
    struct SongSummary: Decodable, Identifiable, Hashable {
        struct Drums: Decodable, Hashable { let status: String? }
        struct Analysis: Decodable, Hashable { let bpm: Double? }

        let id: String
        let title: String?
        let status: String?
        let drums: Drums?
        let analysis: Analysis?

        var name: String { title?.nonEmpty ?? "Untitled" }
        var hasDrums: Bool { drums?.status == "ready" }
        /// Split and analyzed, so it has a beat map.
        var isReady: Bool { status == nil || status == "ready" }
    }

    enum Failure: LocalizedError {
        case notStemStudio, status(Int, String)

        var errorDescription: String? {
            switch self {
            case .notStemStudio: "That address isn't a Stem Studio server."
            case .status(let code, let detail): detail.isEmpty ? "Stem Studio answered with error \(code)." : detail
            }
        }
    }

    /// From what the user typed: "192.168.1.20:8765", "my-mac.local:8765" or a full URL.
    init?(address: String) {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "http://" + text }
        guard let url = URL(string: text), url.host() != nil else { return nil }
        base = url
    }

    init(base: URL) { self.base = base }

    func checkIt() async throws {
        struct Health: Decodable { let app: String }
        let h: Health = try await get("api/health", timeout: 4)
        guard h.app == "stemstudio" else { throw Failure.notStemStudio }
    }

    func songs() async throws -> [SongSummary] { try await get("api/songs") }

    /// The song, with its drums when they've been transcribed.
    func song(_ summary: SongSummary) async throws -> StemStudioSong {
        let meta: StemStudioMeta = try await get("api/songs/\(summary.id)")
        let midi = summary.hasDrums ? try await data("api/songs/\(summary.id)/drums.mid", timeout: 30) : nil
        let hits = try midi.map { try StemStudioSong.hits(midi: $0) }
        return try meta.song { _ in hits }
    }

    private func get<T: Decodable>(_ path: String, timeout: TimeInterval = 15) async throws -> T {
        try JSONDecoder().decode(T.self, from: await data(path, timeout: timeout))
    }

    private func data(_ path: String, timeout: TimeInterval) async throws -> Data {
        var request = URLRequest(url: base.appending(path: path), timeoutInterval: timeout)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            struct Detail: Decodable { let detail: String? }
            let detail = (try? JSONDecoder().decode(Detail.self, from: data))?.detail ?? ""
            throw Failure.status(http.statusCode, detail)
        }
        return data
    }
}
