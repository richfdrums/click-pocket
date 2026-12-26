import Foundation

/// The 808 kit, synthesized after the drum machine's circuits: a long tuned kick, a snappy
/// snare, metal made of six square waves, and tuned toms. It has no rimshot, cross-stick, ride
/// or bell of its own: the rim (with a little snare) and the rim stand in for the first two,
/// the cymbal and the cowbell for the others.
///
/// The same recipe is in tools/make_samples.py, which renders it for listening.
enum Synth808 {
    static func render(_ piece: DrumPiece, sampleRate sr: Double) -> [Float] {
        let samples: [Double]
        switch piece {
        case .kick: samples = kick(sr)
        case .snare: samples = snare(sr)
        case .rimshot: samples = rimshot(sr)
        case .crossStick: samples = rim(sr)
        case .hatClosed: samples = metal(0.2, decay: 0.04, sr)
        case .hatTight: samples = metal(0.1, decay: 0.018, sr)
        case .hatHalf: samples = metal(0.6, decay: 0.14, sr)
        case .hatOpen: samples = metal(1.2, decay: 0.35, sr)
        case .hatPedal: samples = metal(0.12, decay: 0.025, band: 8_000, cutoff: 5_000, sr)
        case .tomHigh: samples = tom(200, 0.6, decay: 0.15, sr)
        case .tomMid: samples = tom(145, 0.75, decay: 0.19, sr)
        case .tomFloor: samples = tom(100, 0.9, decay: 0.24, sr)
        case .ride: samples = cymbal(1.8, decay: 0.55, sr)
        case .rideBell: samples = cowbell(sr)
        case .crash: samples = cymbal(2.6, decay: 0.85, sr)
        }
        let peak = peak(piece)
        return samples.map { Float($0 * peak) }
    }

    /// How loud each piece is, so the 808 sits in the same mix as the sampled kits.
    private static func peak(_ piece: DrumPiece) -> Double {
        switch piece {
        case .kick: return 0.407
        case .snare: return 0.618
        case .rimshot: return 0.89
        case .crossStick: return 0.517
        case .hatClosed: return 0.315
        case .hatTight: return 0.392
        case .hatHalf: return 0.285
        case .hatOpen: return 0.319
        case .hatPedal: return 0.227
        case .tomHigh: return 0.324
        case .tomMid: return 0.312
        case .tomFloor: return 0.317
        case .ride: return 0.232
        case .rideBell: return 0.338
        case .crash: return 0.361
        }
    }

    // MARK: Pieces, each with its own peak at 1

    private static func kick(_ sr: Double) -> [Double] {
        var phase = 0.0
        return make(1.4, sr) { t in
            phase += 2 * .pi * (50 + 90 * exp(-t / 0.012)) / sr
            return sin(phase) * exp(-t / 0.42) + 0.15 * sine(1500, t) * exp(-t / 0.0015)
        }
    }

    private static func snare(_ sr: Double) -> [Double] {
        var noise = Synth.Noise()
        var hp = Synth.HighPass(cutoff: 1800, sampleRate: sr)
        return make(0.4, sr) { t in
            let body = sine(180, t) * exp(-t / 0.075) + 0.6 * sine(331, t) * exp(-t / 0.05)
            return 0.7 * body + 0.8 * hp.process(noise.next()) * exp(-t / 0.085)
        }
    }

    private static func rim(_ sr: Double) -> [Double] {
        var hp = Synth.HighPass(cutoff: 400, sampleRate: sr)
        return make(0.07, sr) { t in
            let x = sine(1667, t) * exp(-t / 0.007) + 0.8 * sine(455, t) * exp(-t / 0.006)
            return hp.process(tanh(2.5 * x))
        }
    }

    private static func rimshot(_ sr: Double) -> [Double] {
        let rim = rim(sr)
        let mixed = snare(sr).enumerated().map { i, x in (i < rim.count ? rim[i] : 0) + 0.45 * x }
        return normalized(mixed)
    }

    private static func metal(_ seconds: Double, decay: Double, band: Double = 10_000, cutoff: Double = 7_000,
                              _ sr: Double) -> [Double] {
        var bp = BandPass(band, q: 1, sampleRate: sr)
        var hp1 = Synth.HighPass(cutoff: cutoff, sampleRate: sr)
        var hp2 = Synth.HighPass(cutoff: cutoff, sampleRate: sr)
        return make(seconds, sr) { t in
            hp2.process(hp1.process(bp.process(squares(t, sr)))) * exp(-t / decay)
        }
    }

    private static func cymbal(_ seconds: Double, decay: Double, _ sr: Double) -> [Double] {
        var low = BandPass(3440, q: 1.5, sampleRate: sr)
        var high = BandPass(9000, q: 0.8, sampleRate: sr)
        var hp1 = Synth.HighPass(cutoff: 2500, sampleRate: sr)
        var hp2 = Synth.HighPass(cutoff: 6000, sampleRate: sr)
        var noise = Synth.Noise()
        return make(seconds, sr) { t in
            let x = squares(t, sr)
            let a = hp1.process(low.process(x)) * exp(-t / decay)
            let b = hp2.process(high.process(x + 0.25 * noise.next())) * exp(-t / (decay * 0.7))
            return a + 1.4 * b
        }
    }

    private static func tom(_ pitch: Double, _ seconds: Double, decay: Double, _ sr: Double) -> [Double] {
        var phase = 0.0
        var noise = Synth.Noise()
        return make(seconds, sr) { t in
            phase += 2 * .pi * pitch * (1 + 0.35 * exp(-t / 0.035)) / sr
            return sin(phase) * exp(-t / decay) + 0.06 * noise.next() * exp(-t / 0.03)
        }
    }

    private static func cowbell(_ sr: Double) -> [Double] {
        var bp = BandPass(880, q: 1.4, sampleRate: sr)
        return make(0.9, sr) { t in
            let x = square(540, t, sr) + square(800, t, sr)
            return bp.process(x) * (0.6 * exp(-t / 0.035) + 0.4 * exp(-t / 0.3))
        }
    }

    // MARK: Parts

    /// `seconds` of f(t) with a 0.8 ms fade-in, a 30 ms fade-out and its peak at 1.
    private static func make(_ seconds: Double, _ sr: Double, _ f: (Double) -> Double) -> [Double] {
        let n = Int(seconds * sr)
        var out = [Double](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / sr
            out[i] = f(t) * min(1, t / 0.0008) * min(1, Double(n - i) / (0.03 * sr))
        }
        return normalized(out)
    }

    private static func normalized(_ samples: [Double]) -> [Double] {
        let top = samples.reduce(0) { max($0, abs($1)) }
        return top > 0 ? samples.map { $0 / top } : samples
    }

    private static func sine(_ f: Double, _ t: Double) -> Double { sin(2 * .pi * f * t) }

    /// The metal of the hats and cymbals: six detuned squares.
    private static func squares(_ t: Double, _ sr: Double) -> Double {
        var sum = 0.0
        for f in [205.3, 304.4, 369.6, 522.7, 540.0, 800.0] { sum += square(f * 1.7, t, sr) }
        return sum / 6
    }

    /// A square wave with its two jumps a period smoothed over a sample each side (PolyBLEP),
    /// which takes most of the aliasing out.
    private static func square(_ f: Double, _ t: Double, _ sr: Double) -> Double {
        let phase = (f * t).truncatingRemainder(dividingBy: 1)
        let step = f / sr
        func blep(_ p: Double) -> Double {
            if p < step {
                let x = p / step
                return x + x - x * x - 1
            }
            if p > 1 - step {
                let x = (p - 1) / step
                return x * x + x + x + 1
            }
            return 0
        }
        return (phase < 0.5 ? 1.0 : -1.0) + blep(phase) - blep((phase + 0.5).truncatingRemainder(dividingBy: 1))
    }

    /// A biquad band-pass (RBJ cookbook, 0 dB at the centre).
    private struct BandPass {
        private let b0, a1, a2: Double
        private var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

        init(_ f: Double, q: Double, sampleRate: Double) {
            let w = 2 * .pi * f / sampleRate
            let alpha = sin(w) / (2 * q)
            b0 = alpha / (1 + alpha)
            a1 = -2 * cos(w) / (1 + alpha)
            a2 = (1 - alpha) / (1 + alpha)
        }

        mutating func process(_ x: Double) -> Double {
            let y = b0 * (x - x2) - a1 * y1 - a2 * y2
            (x2, x1, y2, y1) = (x1, x, y1, y)
            return y
        }
    }
}
