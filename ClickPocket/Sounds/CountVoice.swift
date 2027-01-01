import AVFoundation
import Observation

/// A voice that can say the stage's count, "one, two, three ...", in place of the click.
///
/// Two kinds: a **recording** (eight files, `count-<id>-1.caf` to `count-<id>-8.caf`, cut by
/// tools/make_voice.py into ClickPocket/Sounds/Voices), and **speech** the phone makes itself
/// (`SpeechWords`), which is never bundled. To add a recording: run the tool with a new id and add an
/// entry to `all`. These sounds are in no sound list, and samples.json doesn't know them.
struct CountVoice: Identifiable, Sendable {
    enum Origin: Sendable {
        case recording
        /// An installed system voice, by name and language (its best quality is used).
        case speech(name: String, language: String)
    }

    let id: String
    /// As the stage's row and the Voice sheet say it.
    let name: String
    /// Under the name in the Voice sheet.
    let detail: String
    let origin: Origin
    /// For a recording: who made it, listed in Sound credits.
    let credit: SoundCredit?

    /// TyLean's recording first, and the default; Samantha after it.
    static let all: [CountVoice] = [
        CountVoice(id: "tylean", name: "TyLean", detail: "A recording by TyLean Tuijl", origin: .recording,
                   credit: SoundCredit(
                    library: "Counting_1_to_10", spoken: "Counting one to ten",
                    lines: ["Voice by TyLean Tuijl", "The TyLean voice for counting songs in", "Licensed CC BY 3.0",
                            "Changed for ClickPocket: cut into eight words, trimmed, and leveled."],
                    source: URL(string: "https://freesound.org/people/TyLean/sounds/390514/")!,
                    license: URL(string: "https://creativecommons.org/licenses/by/3.0/")!,
                    marker: CountWords.id(voice: "tylean", word: 1))),
        CountVoice(id: "samantha", name: "Samantha", detail: "Apple's voice, made on this phone",
                   origin: .speech(name: "Samantha", language: "en-US"), credit: nil),
    ]

    static var `default`: CountVoice { all[0] }

    /// The credits of the recordings the app has, for Sound credits. A speech voice isn't in the app, so it has none.
    static var shippedCredits: [SoundCredit] {
        all.filter { if case .recording = $0.origin { return $0.isAvailable } else { return false } }.compactMap(\.credit)
    }

    /// Has the system's answer about the phone's voices ready before the stage needs it, off the main thread.
    static func warmUp() {
        Task.detached(priority: .utility) {
            for voice in all { _ = voice.isAvailable }
        }
    }

    static func voice(_ id: String?) -> CountVoice? { all.first { $0.id == id } }

    /// The file names of a recording's eight words.
    var files: [String] { (1...8).map { "count-\(id)-\($0).caf" } }

    /// Whether the phone has it: a recording's files are in the app, a speech voice is installed.
    var isAvailable: Bool {
        switch origin {
        case .recording: return files.allSatisfy { Bundle.main.url(forResource: $0, withExtension: nil) != nil }
        case .speech(let name, let language): return SpeechWords.isInstalled(name: name, language: language)
        }
    }

    /// The eight words, made ready (`CountWords.prepare`). Nil if they can't be made. The work is off the
    /// main thread, and a speech voice's is also spread over time, so the screen doesn't wait for it.
    @MainActor
    static func makeWords(_ voice: CountVoice) async -> CountWordSet? {
        let id = voice.id
        switch voice.origin {
        case .recording:
            let urls = voice.files.compactMap { Bundle.main.url(forResource: $0, withExtension: nil) }
            guard urls.count == 8 else { return nil }
            return await Task.detached(priority: .userInitiated) {
                let words = urls.compactMap { SoundBank.decode($0, sampleRate: CountWords.rate) }
                return words.count == 8 ? CountWords.prepare(voice: id, words: words) : nil
            }.value
        case .speech(let name, let language):
            guard let spoken = SpeechWords.voice(named: name, language: language),
                  let said = await SpeechWords.say(with: spoken) else { return nil }
            return await Task.detached(priority: .userInitiated) {
                let words = said.compactMap { SoundBank.resample($0.samples, from: $0.rate, to: CountWords.rate) }
                return words.count == 8 ? CountWords.prepare(voice: id, words: words) : nil
            }.value
        }
    }
}

/// The voices the phone has, and whether each one's words are ready. The stage plays the click until they are.
@MainActor
@Observable
final class CountVoices {
    enum State: Equatable {
        case making, ready, failed
    }

    /// The voices to choose from: the ones the phone has.
    private(set) var available: [CountVoice]
    private(set) var states: [String: State] = [:]

    @ObservationIgnored private var sets: [String: CountWordSet] = [:]
    @ObservationIgnored private var tasks: [String: Task<Bool, Never>] = [:]
    @ObservationIgnored private let isAvailable: (CountVoice) -> Bool
    @ObservationIgnored private let make: (CountVoice) async -> CountWordSet?

    /// Tests pass their own.
    init(isAvailable: @escaping (CountVoice) -> Bool = { $0.isAvailable },
         make: @escaping (CountVoice) async -> CountWordSet? = { await CountVoice.makeWords($0) }) {
        self.isAvailable = isAvailable
        self.make = make
        available = CountVoice.all.filter(isAvailable)
    }

    /// Looks again at what's installed, as a voice may have been downloaded since.
    func refresh() {
        SpeechWords.forgetInstalled()
        available = CountVoice.all.filter(isAvailable)
    }

    /// What to say of a voice on the stage.
    enum Status {
        case ready, making, failed, missing

        /// At the right end of the stage's row.
        func words(_ name: String) -> String {
            switch self {
            case .ready: return name
            case .making: return "Getting ready…"
            case .failed: return "Using the click"
            case .missing: return "No voice"
            }
        }

        /// For VoiceOver, as the row's value.
        var spoken: String {
            switch self {
            case .ready: return ""
            case .making: return "Getting ready. The click plays until it is."
            case .failed: return "Couldn't be made. The click plays."
            case .missing: return "This phone has no voice."
            }
        }
    }

    func status(of voice: CountVoice) -> Status {
        switch states[voice.id] {
        case .making: return .making
        case .failed: return .failed
        case .ready, nil: return .ready
        }
    }

    /// The voice's words, if they're ready.
    func words(for voice: CountVoice) -> CountWordSet? { states[voice.id] == .ready ? sets[voice.id] : nil }

    /// Makes the voice's words, or waits for them if they're being made. True when they're ready. A voice
    /// that failed is tried again.
    @discardableResult
    func prepare(_ voice: CountVoice) async -> Bool {
        if states[voice.id] == .ready { return true }
        if let task = tasks[voice.id] { return await task.value }
        states[voice.id] = .making
        let task = Task { [make] () -> Bool in
            let made = await make(voice)
            if let made {
                CountWordTable.shared.store(made)
                self.sets[voice.id] = made
            }
            self.states[voice.id] = made == nil ? .failed : .ready
            self.tasks[voice.id] = nil
            return made != nil
        }
        tasks[voice.id] = task
        return await task.value
    }
}
