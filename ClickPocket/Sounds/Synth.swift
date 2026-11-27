import Foundation

/// The synthesized sounds: the click sounds, made from sines, filtered noise and decaying
/// envelopes, and an electronic kit after analog drum machine recipes.
enum Synth {
    static let peak: Float = 0.9

    enum Kind: String, CaseIterable, Sendable {
        case woodblockHigh, woodblock, beepHigh, beep, rim, cowbell, hihat, click
        case kick, snare, clap, hatClosed, hatOpen, tomHigh, tomLow, ride, crash, shaker

        static let clickSounds: [Kind] = [.woodblockHigh, .woodblock, .beepHigh, .beep, .rim, .cowbell, .hihat, .click]

        var name: String {
            switch self {
            case .woodblockHigh: return "Woodblock (high)"
            case .woodblock: return "Woodblock"
            case .beepHigh: return "Beep (high)"
            case .beep: return "Beep"
            case .rim: return "Rim"
            case .cowbell: return "Cowbell"
            case .hihat: return "Hi-hat tick"
            case .click: return "Click"
            case .kick: return "Electronic kick"
            case .snare: return "Electronic snare"
            case .clap: return "Electronic clap"
            case .hatClosed: return "Electronic closed hi-hat"
            case .hatOpen: return "Electronic open hi-hat"
            case .tomHigh: return "Electronic high tom"
            case .tomLow: return "Electronic low tom"
            case .ride: return "Electronic ride"
            case .crash: return "Electronic crash"
            case .shaker: return "Electronic shaker"
            }
        }

        var shortName: String {
            switch self {
            case .woodblockHigh: return "Blk Hi"
            case .woodblock: return "Block"
            case .beepHigh: return "Beep Hi"
            case .beep: return "Beep"
            case .rim: return "Rim"
            case .cowbell: return "Bell"
            case .hihat: return "Tick"
            case .click: return "Click"
            case .kick: return "E kick"
            case .snare: return "E snare"
            case .clap: return "E clap"
            case .hatClosed: return "E HH"
            case .hatOpen: return "E OH"
            case .tomHigh: return "E tom hi"
            case .tomLow: return "E tom lo"
            case .ride: return "E ride"
            case .crash: return "E crash"
            case .shaker: return "E shkr"
            }
        }
    }

    static func render(_ sound: Kind, sampleRate sr: Double) -> [Float] {
        switch sound {
        case .woodblockHigh: return woodblock(1150, sr)
        case .woodblock: return woodblock(800, sr)
        case .beepHigh: return beep(1500, sr)
        case .beep: return beep(1000, sr)
        case .rim: return rim(sr)
        case .cowbell: return cowbell(sr)
        case .hihat: return hihat(sr)
        case .click: return click(sr)
        case .kick: return kick(sr)
        case .snare: return snare(sr)
        case .clap: return clap(sr)
        case .hatClosed: return metal(0.12, decay: 0.035, cutoff: 7000, sr)
        case .hatOpen: return metal(0.6, decay: 0.25, cutoff: 7000, sr)
        case .tomHigh: return tom(210, sr)
        case .tomLow: return tom(130, sr)
        case .ride: return ride(sr)
        case .crash: return crash(sr)
        case .shaker: return shaker(sr)
        }
    }

    // MARK: Drums (analog drum machine recipes)

    /// A sine falling from 150 to 48 Hz, with a short click on top.
    private static func kick(_ sr: Double) -> [Float] {
        var phase = 0.0
        return make(0.45, sr) { t in
            let f = 48 + 102 * exp(-t / 0.03)
            phase += 2 * .pi * f / sr
            return sin(phase) * exp(-t / 0.18) + 0.25 * sine(1800, t) * exp(-t / 0.002)
        }
    }

    private static func snare(_ sr: Double) -> [Float] {
        var noise = Noise()
        var hp = HighPass(cutoff: 1200, sampleRate: sr)
        return make(0.3, sr) { t in
            0.6 * (sine(185, t) + 0.5 * sine(330, t)) * exp(-t / 0.05) + hp.process(noise.next()) * exp(-t / 0.08)
        }
    }

    /// Three quick bursts of noise, then a tail.
    private static func clap(_ sr: Double) -> [Float] {
        var noise = Noise()
        var hp = HighPass(cutoff: 900, sampleRate: sr)
        return make(0.35, sr) { t in
            let bursts = [0.0, 0.011, 0.022].reduce(0.0) { sum, at in t >= at ? sum + exp(-(t - at) / 0.004) : sum }
            let tail = t >= 0.03 ? 0.6 * exp(-(t - 0.03) / 0.09) : 0
            return hp.process(noise.next()) * min(1, bursts + tail)
        }
    }

    /// Six detuned square waves, high-passed: the 808's cymbal metal, for hats.
    private static func metal(_ seconds: Double, decay: Double, cutoff: Double, _ sr: Double) -> [Float] {
        let freqs = [205.3, 304.4, 369.6, 522.7, 540.0, 800.0]
        var hp1 = HighPass(cutoff: cutoff, sampleRate: sr)
        var hp2 = HighPass(cutoff: cutoff, sampleRate: sr)
        return make(seconds, sr) { t in
            let sq = freqs.reduce(0.0) { $0 + (sin(2 * .pi * $1 * 1.7 * t) >= 0 ? 1 : -1) }
            return hp2.process(hp1.process(sq)) * exp(-t / decay)
        }
    }

    private static func tom(_ f: Double, _ sr: Double) -> [Float] {
        var phase = 0.0
        return make(0.5, sr) { t in
            phase += 2 * .pi * f * (1 + 0.5 * exp(-t / 0.04)) / sr
            return sin(phase) * exp(-t / 0.16)
        }
    }

    /// Metal with a bell tone, ringing.
    private static func ride(_ sr: Double) -> [Float] {
        let freqs = [205.3, 304.4, 369.6, 522.7, 540.0, 800.0]
        var hp = HighPass(cutoff: 4000, sampleRate: sr)
        return make(1.2, sr) { t in
            let sq = freqs.reduce(0.0) { $0 + (sin(2 * .pi * $1 * 2.3 * t) >= 0 ? 1 : -1) }
            return 0.6 * hp.process(sq) * exp(-t / 0.5) + 0.4 * sine(3100, t) * exp(-t / 0.35)
        }
    }

    private static func crash(_ sr: Double) -> [Float] {
        var noise = Noise()
        var hp = HighPass(cutoff: 3000, sampleRate: sr)
        let freqs = [205.3, 304.4, 369.6, 522.7, 540.0, 800.0]
        return make(1.6, sr) { t in
            let sq = freqs.reduce(0.0) { $0 + (sin(2 * .pi * $1 * 1.4 * t) >= 0 ? 1 : -1) } / 6
            return hp.process(noise.next() * 0.7 + sq * 0.5) * exp(-t / 0.6)
        }
    }

    private static func shaker(_ sr: Double) -> [Float] {
        var noise = Noise()
        var hp = HighPass(cutoff: 5000, sampleRate: sr)
        return make(0.12, sr) { t in hp.process(noise.next()) * min(1, t / 0.012) * exp(-t / 0.035) }
    }

    private static func woodblock(_ f: Double, _ sr: Double) -> [Float] {
        var noise = Noise()
        return make(0.12, sr) { t in
            sine(f, t) * exp(-t / 0.025) + 0.5 * sine(2.76 * f, t) * exp(-t / 0.010)
                + 0.3 * noise.next() * exp(-t / 0.0015)
        }
    }

    /// Flat, then a quick release: an electronic metronome's beep.
    private static func beep(_ f: Double, _ sr: Double) -> [Float] {
        make(0.07, sr) { t in sine(f, t) * (t < 0.03 ? 1 : exp(-(t - 0.03) / 0.008)) }
    }

    private static func rim(_ sr: Double) -> [Float] {
        var noise = Noise()
        var hp = HighPass(cutoff: 2000, sampleRate: sr)
        return make(0.08, sr) { t in
            hp.process(noise.next()) * exp(-t / 0.004) + 0.6 * sine(1750, t) * exp(-t / 0.012)
                + 0.4 * sine(520, t) * exp(-t / 0.008)
        }
    }

    /// Two detuned square-ish tones (the first three odd harmonics), as drum machines make one.
    private static func cowbell(_ sr: Double) -> [Float] {
        func tone(_ f: Double, _ t: Double) -> Double { sine(f, t) + sine(3 * f, t) / 3 + sine(5 * f, t) / 5 }
        return make(0.5, sr) { t in (tone(562, t) + tone(845, t)) * (0.7 * exp(-t / 0.05) + 0.3 * exp(-t / 0.25)) }
    }

    private static func hihat(_ sr: Double) -> [Float] {
        var noise = Noise()
        var hp1 = HighPass(cutoff: 7000, sampleRate: sr)
        var hp2 = HighPass(cutoff: 7000, sampleRate: sr)
        return make(0.08, sr) { t in hp2.process(hp1.process(noise.next())) * exp(-t / 0.015) }
    }

    private static func click(_ sr: Double) -> [Float] {
        make(0.025, sr) { t in sine(3000, t) * exp(-t / 0.0025) }
    }

    /// Samples `seconds` long, with a 0.8 ms fade-in (no pop) and the peak at `peak`.
    private static func make(_ seconds: Double, _ sr: Double, _ f: (Double) -> Double) -> [Float] {
        let n = Int(seconds * sr)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / sr
            out[i] = Float(f(t) * min(1, t / 0.0008))
        }
        let top = out.map(abs).max() ?? 0
        if top > 0 { for i in out.indices { out[i] *= peak / top } }
        return out
    }

    private static func sine(_ f: Double, _ t: Double) -> Double { sin(2 * .pi * f * t) }

    /// Seeded white noise, so a sound is the same every launch.
    private struct Noise {
        private var state: UInt32 = 0x1234_5678
        mutating func next() -> Double {
            state = state &* 1_664_525 &+ 1_013_904_223
            return Double(state) / Double(UInt32.max) * 2 - 1
        }
    }

    private struct HighPass {
        private let a: Double
        private var lastIn = 0.0, lastOut = 0.0
        init(cutoff: Double, sampleRate: Double) {
            let rc = 1 / (2 * .pi * cutoff)
            a = rc / (rc + 1 / sampleRate)
        }
        mutating func process(_ x: Double) -> Double {
            lastOut = a * (lastOut + x - lastIn)
            lastIn = x
            return lastOut
        }
    }
}
