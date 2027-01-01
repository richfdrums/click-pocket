import Foundation
import Synchronization

/// One voice's eight words, "one" to "eight", made ready for the stage: trimmed, leveled, and each with
/// where in it the word is heard to start.
struct CountWordSet: Sendable {
    struct Word: Sendable {
        /// The word as a sound, in the bank ("count.tylean.3").
        let sound: SoundID
        /// At `CountWords.rate`, mono.
        let samples: [Float]
        /// Seconds from the word's first sample to where it is heard to start (`CountWords.heardAt`).
        let heardAt: Double
    }

    let voice: String
    /// "one" first.
    let words: [Word]

    var sounds: [SoundID] { words.map(\.sound) }
}

/// What makes a voice's words fit the count: the same rules for a recording and for a voice the phone
/// makes, so they sit in one pattern side by side.
///
/// **Trimming.** A word starts where its loudness (5 ms RMS) first reaches -45 dB under its loudest
/// moment and ends where it last does. That keeps the soft "th" of three and the tail of six, whose gap
/// inside stays, and drops the silence and the noise around them.
///
/// **Placing.** A word is not heard to start at its first sound. Six and seven begin with a long s, three
/// and four with a soft th or f, and the ear puts the beat where the voice comes in, not at the hiss. So
/// each word has `heardAt`: the moment the part under 1 kHz (the voice; a hiss has next to nothing there)
/// first reaches -14 dB under its own loudest. `Song.pattern` starts the word that long before its beat,
/// so that moment lands on the beat. The word's first sample can't be earlier than Play, so "one" (whose
/// `heardAt` is a few milliseconds) starts on beat 1 itself.
///
/// **Leveling.** The eight words get one loudness, that of the default click sound (the loudest 100 ms,
/// K-weighted, as tools/make_samples.py measures the kits), then one shared gain keeps the loudest
/// peak under -1 dBFS, so the words stay equal.
enum CountWords {
    /// The words are kept at this rate, and the bank converts them to the output's.
    static let rate = 48_000.0
    /// The choke group of the words: each cuts off the one before, and it's not the hi-hats' (1).
    static let chokeGroup: Int32 = 2
    /// Most a word is started ahead of its beat, in beats: at a fast tempo a long lead would begin it
    /// as the word before is half said.
    static let mostLead = 0.5

    static let trimDB = -45.0
    static let heardDB = -14.0
    static let voiceCutoff = 1000.0
    static let peakLimit: Float = 0.89

    private static let window = 240  // 5 ms
    private static let hop = 48  // 1 ms

    static func id(voice: String, word n: Int) -> SoundID { SoundID("count.\(voice).\(n)") }

    /// The eight words, made ready. Nil unless there are eight that have a sound in them.
    static func prepare(voice: String, words raw: [[Float]]) -> CountWordSet? {
        guard raw.count == 8 else { return nil }
        let trimmed = raw.map(trim)
        guard trimmed.allSatisfy({ $0.count > window && $0.contains { abs($0) > 1e-4 } }) else { return nil }
        let target = loudness(Synth.render(.woodblock, sampleRate: rate))
        var leveled = trimmed.map { word -> [Float] in
            let gain = Float(pow(10, (target - loudness(word)) / 20))
            return word.map { $0 * gain }
        }
        let peak = leveled.lazy.flatMap { $0 }.reduce(Float(0)) { max($0, abs($1)) }
        if peak > peakLimit {
            let down = peakLimit / peak
            leveled = leveled.map { $0.map { $0 * down } }
        }
        let words = leveled.enumerated().map { i, samples in
            CountWordSet.Word(sound: id(voice: voice, word: i + 1), samples: samples, heardAt: heardAt(samples))
        }
        return CountWordSet(voice: voice, words: words)
    }

    /// Without the silence before the word and after it, with a 2 ms fade in and a 10 ms one out.
    static func trim(_ word: [Float]) -> [Float] {
        let level = envelope(word)
        guard let peak = level.max(), peak > 0 else { return word }
        let floor = peak * Float(pow(10, trimDB / 20))
        guard let first = level.firstIndex(where: { $0 >= floor }), let last = level.lastIndex(where: { $0 >= floor }) else {
            return word
        }
        var out = Array(word[(first * hop)..<min(word.count, last * hop + window)])
        let fadeIn = min(out.count / 4, 96), fadeOut = min(out.count / 4, 480)
        for i in 0..<fadeIn { out[i] *= Float(i) / Float(fadeIn) }
        for i in 0..<fadeOut { out[out.count - 1 - i] *= 0.5 * (1 - cos(.pi * Float(i) / Float(fadeOut))) }
        return out
    }

    /// Seconds into `word` where it is heard to start: see the comment on the type.
    static func heardAt(_ word: [Float]) -> Double {
        let level = envelope(lowPass(word, cutoff: voiceCutoff))
        guard let peak = level.max(), peak > 0,
              let first = level.firstIndex(where: { $0 >= peak * Float(pow(10, heardDB / 20)) }) else { return 0 }
        // The envelope at `first` is the window that starts there; the word is heard from its middle.
        return Double(first * hop + window / 2) / rate
    }

    /// The loudest 100 ms, K-weighted (ITU-R BS.1770's two filters at 48 kHz), in dB: the same as
    /// `loudness` in tools/make_samples.py, so the words and the kits are measured alike.
    static func loudness(_ samples: [Float]) -> Double {
        let k = biquad(biquad(samples, 1.53512485958697, -2.69169618940638, 1.19839281085285,
                              -1.69065929318241, 0.73248077421585),
                       1.0, -2.0, 1.0, -1.99004745483398, 0.99007225036621)
        var total = [Double](repeating: 0, count: k.count + 1)
        for (i, v) in k.enumerated() { total[i + 1] = total[i] + Double(v) * Double(v) }
        let span = Int(rate) / 10, step = Int(rate) / 100
        var best = 0.0
        for i in stride(from: 0, to: max(1, k.count), by: step) {
            best = max(best, total[min(i + span, k.count)] - total[i])
        }
        return 10 * log10(best / Double(span) + 1e-20)
    }

    // MARK: Filters

    /// The RMS of each 5 ms window, a window every millisecond.
    private static func envelope(_ x: [Float]) -> [Float] {
        guard x.count > window else { return [] }
        var total = [Double](repeating: 0, count: x.count + 1)
        for (i, v) in x.enumerated() { total[i + 1] = total[i] + Double(v) * Double(v) }
        return stride(from: 0, through: x.count - window, by: hop).map { i in
            Float(((total[i + window] - total[i]) / Double(window)).squareRoot())
        }
    }

    private static func lowPass(_ x: [Float], cutoff: Double) -> [Float] {
        let w = 2 * Double.pi * cutoff / rate
        let alpha = sin(w) / (2 * 0.7071067811865476)
        let a0 = 1 + alpha
        let b = (1 - cos(w)) / 2 / a0
        return biquad(x, b, 2 * b, b, -2 * cos(w) / a0, (1 - alpha) / a0)
    }

    private static func biquad(_ x: [Float], _ b0: Double, _ b1: Double, _ b2: Double, _ a1: Double, _ a2: Double) -> [Float] {
        var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
        return x.map { sample in
            let v = Double(sample)
            let y = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = v; y2 = y1; y1 = y
            return Float(y)
        }
    }
}

/// The prepared words, where the bank can get them: a bank decodes a sound from a source it is
/// asked for by id, and the words are not in any list the catalog offers.
final class CountWordTable: Sendable {
    static let shared = CountWordTable()
    private let table = Mutex<[SoundID: [Float]]>([:])

    func store(_ set: CountWordSet) {
        table.withLock { t in for w in set.words { t[w.sound] = w.samples } }
    }

    func source(_ id: SoundID) -> SoundInfo.Source? {
        table.withLock { $0[id] }.map { .samples($0, rate: CountWords.rate) }
    }
}

extension SoundID {
    /// One of a count voice's words. Such a sound is in no sound list.
    var isCountWord: Bool { rawValue.hasPrefix("count.") }
}
