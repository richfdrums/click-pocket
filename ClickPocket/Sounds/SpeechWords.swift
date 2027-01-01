import AVFoundation
import Synchronization

/// Words a voice on the phone says, recorded as it says them with `AVSpeechSynthesizer.write`. Apple's
/// audio is never in the app or the repo: it is made here, on the phone, and kept in memory.
enum SpeechWords {
    static let words = ["one", "two", "three", "four", "five", "six", "seven", "eight"]

    /// The installed voice of that name and language, in the best quality there is: a phone may have
    /// Samantha in more than one (compact, enhanced, premium). The better ones are named "Samantha (Enhanced)".
    static func voice(named name: String, language: String) -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == language && ($0.name == name || $0.name.hasPrefix(name + " ")) }
            .max { $0.quality.rawValue < $1.quality.rawValue }
    }

    private static let installed = Mutex<[String: Bool]>([:])

    /// Whether the phone has the voice. Asking the system takes a few dozen milliseconds, so the answer is kept
    /// until `forgetInstalled`, and `warmUp` asks away from the main thread at launch.
    static func isInstalled(name: String, language: String) -> Bool {
        let key = "\(language)/\(name)"
        if let known = installed.withLock({ $0[key] }) { return known }
        let found = voice(named: name, language: language) != nil
        installed.withLock { $0[key] = found }
        return found
    }

    /// For when a voice may have been downloaded or removed since: ask the system again next time.
    static func forgetInstalled() { installed.withLock { $0 = [:] } }

    /// The eight words as the voice said them, each at the rate it came in. Nil if any one couldn't be made.
    /// It returns quickly and waits for the audio without holding up the main thread; the synthesizer
    /// is made here because it delivers what it has made on the main run loop.
    @MainActor
    static func say(with voice: AVSpeechSynthesisVoice) async -> [(samples: [Float], rate: Double)]? {
        var said: [(samples: [Float], rate: Double)] = []
        for word in words {
            guard let one = await speak(word, with: voice) else { return nil }
            said.append(one)
        }
        return said
    }

    @MainActor
    private static func speak(_ text: String, with voice: AVSpeechSynthesisVoice) async -> (samples: [Float], rate: Double)? {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        let capture = Capture()
        let synthesizer = AVSpeechSynthesizer()
        synthesizer.write(utterance) { capture.add($0) }
        // The empty buffer that ends the speech should come. If it doesn't, a word that has gone
        // quiet for a while is taken as said, and one that never began is given up on.
        let began = ContinuousClock.now
        while true {
            try? await Task.sleep(for: .milliseconds(50))
            let (count, idle, done) = capture.status()
            if done || (count > 0 && idle > 0.6) { break }
            if count == 0 && began.duration(to: .now) > .seconds(10) { break }
        }
        withExtendedLifetime(synthesizer) {}
        return capture.result()
    }

    /// What `write` gives, gathered on whatever thread it calls from.
    private final class Capture: Sendable {
        private struct State {
            var samples: [Float] = []
            var rate = 0.0
            var done = false
            var last = ContinuousClock.now
        }
        private let state = Mutex(State())

        func add(_ buffer: AVAudioBuffer) {
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            state.withLock { s in
                let n = Int(pcm.frameLength)
                if n == 0 {
                    s.done = true
                    return
                }
                s.rate = pcm.format.sampleRate
                s.last = .now
                if let f = pcm.floatChannelData {
                    s.samples.append(contentsOf: UnsafeBufferPointer(start: f[0], count: n))
                } else if let i = pcm.int16ChannelData {
                    s.samples.append(contentsOf: (0..<n).map { Float(i[0][$0]) / 32768 })
                }
            }
        }

        func status() -> (count: Int, idle: Double, done: Bool) {
            state.withLock { s in
                let d = s.last.duration(to: .now).components
                return (s.samples.count, Double(d.seconds) + Double(d.attoseconds) / 1e18, s.done)
            }
        }

        func result() -> (samples: [Float], rate: Double)? {
            state.withLock { $0.samples.isEmpty || $0.rate <= 0 ? nil : ($0.samples, $0.rate) }
        }
    }
}
