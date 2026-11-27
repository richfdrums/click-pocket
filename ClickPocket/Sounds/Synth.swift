import Foundation

/// Every SoundID rendered once at the output's sample rate, in memory the render thread can
/// read without touching Swift arrays.
final class SoundBank: @unchecked Sendable {
    let sampleRate: Double
    /// One buffer per SoundID, by `SoundID.index`.
    let table: UnsafeMutablePointer<UnsafeBufferPointer<Float>>
    let count: Int

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        count = SoundID.allCases.count
        table = .allocate(capacity: count)
        for (i, sound) in SoundID.allCases.enumerated() {
            let samples = Synth.render(sound, sampleRate: sampleRate)
            let buffer = UnsafeMutableBufferPointer<Float>.allocate(capacity: samples.count)
            _ = buffer.initialize(from: samples)
            (table + i).initialize(to: UnsafeBufferPointer(buffer))
        }
    }

    deinit {
        for i in 0..<count { UnsafeMutableBufferPointer(mutating: table[i]).deallocate() }
        table.deallocate()
    }
}

/// The click sounds, made from sines, filtered noise and decaying envelopes.
enum Synth {
    static let peak: Float = 0.9

    static func render(_ sound: SoundID, sampleRate sr: Double) -> [Float] {
        switch sound {
        case .woodblockHigh: return woodblock(1150, sr)
        case .woodblock: return woodblock(800, sr)
        case .beepHigh: return beep(1500, sr)
        case .beep: return beep(1000, sr)
        case .rim: return rim(sr)
        case .cowbell: return cowbell(sr)
        case .hihat: return hihat(sr)
        case .click: return click(sr)
        }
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
