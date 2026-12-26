import Foundation

/// The 808 kit, synthesized after the drum machine's circuits: a long tuned kick, a short snappy
/// snare, metal made of six square waves, and tuned toms with a tail of dull noise. It has no rimshot, cross-stick, ride
/// or bell of its own: the rim (with a little snare) and the rim stand in for the first two,
/// the cymbal and the cowbell for the others.
///
/// The numbers were set by comparing with recordings of the machine; none of that audio is in
/// the app.
enum Synth808 {
    static func render(_ piece: DrumPiece, sampleRate sr: Double) -> [Float] {
        let samples: [Double]
        switch piece {
        case .kick: samples = kick(sr)
        case .snare: samples = snare(sr)
        case .rimshot: samples = rimshot(sr)
        case .crossStick: samples = rim(sr)
        case .hatClosed: samples = closedHat(0.2, decay: 0.0167, sr)
        case .hatTight: samples = closedHat(0.1, decay: 0.0075, sr)
        case .hatHalf: samples = openHat(0.45, decay: 0.09, sr)
        case .hatOpen: samples = openHat(0.5, decay: 0.305, choke: 0.319, sr)
        case .hatPedal: samples = closedHat(0.12, decay: 0.012, cutoff: 5_000, sr)
        case .tomHigh: samples = tom(189, 0.55, drop: 0.023, sweep: 0.011, decay: 0.041, noise: 0.12, dull: 760, sr)
        case .tomMid: samples = tom(135.5, 0.65, drop: 0.031, sweep: 0.011, decay: 0.057, noise: 0.19, dull: 460, sr)
        case .tomFloor: samples = tom(89, 0.8, drop: 0.087, sweep: 0.038, decay: 0.088, noise: 0.3, dull: 360, sr)
        case .ride: samples = cymbal(1.8, body: 0.5, splash: 0.05, shimmer: 0.22, sr)
        case .rideBell: samples = cowbell(sr)
        case .crash: samples = cymbal(2.6, body: 0.78, splash: 0.074, shimmer: 0.41, sr)
        }
        let peak = peak(piece)
        return samples.map { Float($0 * peak) }
    }

    /// The machine's hand clap, which is percussion and no kit piece: noise through a band
    /// around 1.2 kHz, opened by three quick bursts 11 or 12 ms apart and then a fourth that
    /// dies away more slowly into a quiet tail. It stops at 0.6 s, where the tail is over 40 dB
    /// down, so it doesn't run into the next beats.
    static func renderClap(sampleRate sr: Double) -> [Float] {
        var noise = Synth.Noise()
        var hp = Biquad(.highPass, 300, q: 0.9, sampleRate: sr)
        var bp = Biquad(.bandPass, 1_170, q: 1.7, sampleRate: sr)
        let samples = make(0.6, sr) { t in
            var envelope = 0.0
            for start in [0, 0.011, 0.023] where t >= start { envelope += 1.88 * exp(-(t - start) / 0.003) }
            let d = t - 0.031
            if d >= 0 { envelope += exp(-d / 0.0235) + 0.065 * exp(-d / 0.12) + 0.02 * exp(-d / 0.34) }
            return bp.process(hp.process(noise.next())) * envelope
        }
        return samples.map { Float($0 * clapPeak) }
    }

    /// As loud as the 808's snare, by the loudest 100 ms (K-weighted).
    private static let clapPeak = 0.757

    /// How loud each piece is, so the 808 sits in the same mix as the sampled kits: set from the
    /// MIX table in tools/make_samples.py, so measure again after changing a sound.
    private static func peak(_ piece: DrumPiece) -> Double {
        switch piece {
        case .kick: return 0.431
        case .snare: return 0.890
        case .rimshot: return 0.890
        case .crossStick: return 0.629
        case .hatClosed: return 0.516
        case .hatTight: return 0.647
        case .hatHalf: return 0.419
        case .hatOpen: return 0.360
        case .hatPedal: return 0.410
        case .tomHigh: return 0.496
        case .tomMid: return 0.441
        case .tomFloor: return 0.400
        case .ride: return 0.373
        case .rideBell: return 0.581
        case .crash: return 0.522
        }
    }

    // MARK: Pieces, each with its own peak at 1

    /// A ringing filter struck by a short pulse: it starts at the top of its swing, at 130 Hz for
    /// the first 6 ms, then sighs from about 65 Hz down to 50.
    private static func kick(_ sr: Double) -> [Double] {
        var phase = Double.pi / 2
        return make(1.4, sr) { t in
            let pitch = t < 0.006 ? 130 : 49.6 + 18 * exp(-t / 0.035)
            phase += 2 * .pi * pitch / sr
            return sin(phase) * exp(-t / 0.24)
        }
    }

    /// Two short tuned tones and a burst of noise, high-passed and with the top taken off.
    private static func snare(_ sr: Double) -> [Double] {
        var noise = Synth.Noise()
        var hp = Biquad(.highPass, 1_900, q: 0.93, sampleRate: sr)
        var lp = Biquad(.lowPass, 8_400, q: 0.7, sampleRate: sr)
        return make(0.3, sr) { t in
            let body = sine(174, t) * exp(-t / 0.026) + sine(337, t) * exp(-t / 0.01)
            return body + 1.65 * lp.process(hp.process(noise.next())) * exp(-t / 0.031)
        }
    }

    private static func rim(_ sr: Double) -> [Double] {
        var hp = Biquad(.highPass, 430, q: 0.7, sampleRate: sr)
        return make(0.07, sr) { t in
            let x = sine(468, t) * exp(-t / 0.0028) + 2 * sine(1730, t) * exp(-t / 0.0022)
            return hp.process(tanh(6 * x))
        }
    }

    private static func rimshot(_ sr: Double) -> [Double] {
        let rim = rim(sr)
        let mixed = snare(sr).enumerated().map { i, x in (i < rim.count ? rim[i] : 0) + 0.45 * x }
        return normalized(mixed)
    }

    private static func closedHat(_ seconds: Double, decay: Double, cutoff: Double = 9_000,
                                  _ sr: Double) -> [Double] {
        var bp = Biquad(.bandPass, 3_250, q: 0.3, sampleRate: sr)
        var hp1 = Biquad(.highPass, cutoff, q: 0.5, sampleRate: sr)
        var hp2 = Biquad(.highPass, cutoff, q: 0.7, sampleRate: sr)
        return make(seconds, sr) { t in
            hp2.process(hp1.process(bp.process(squares(t, sr)))) * exp(-t / decay)
        }
    }

    /// Lower than the closed hat, and cut off quickly `choke` seconds in, as the machine's is.
    private static func openHat(_ seconds: Double, decay: Double, choke: Double = .infinity,
                                _ sr: Double) -> [Double] {
        var bp = Biquad(.bandPass, 3_000, q: 0.3, sampleRate: sr)
        var hp1 = Biquad(.highPass, 6_800, q: 1.2, sampleRate: sr)
        var hp2 = Biquad(.highPass, 6_800, q: 0.7, sampleRate: sr)
        return make(seconds, sr) { t in
            let envelope = exp(-t / decay) * (t < choke ? 1 : exp(-(t - choke) / 0.015))
            return hp2.process(hp1.process(bp.process(squares(t, sr)))) * envelope
        }
    }

    /// The metal in two bands, each dying away at its own speed: a low one that rings for `body`,
    /// and a high one with a quick `splash` over a longer `shimmer`.
    private static func cymbal(_ seconds: Double, body: Double, splash: Double, shimmer: Double,
                               _ sr: Double) -> [Double] {
        var low = Biquad(.bandPass, 3_440, q: 6, sampleRate: sr)
        var lowCut = Biquad(.highPass, 1_200, q: 0.7, sampleRate: sr)
        var high = Biquad(.bandPass, 7_100, q: 1.5, sampleRate: sr)
        var highCut = Biquad(.highPass, 11_000, q: 0.7, sampleRate: sr)
        return make(seconds, sr) { t in
            let x = squares(t, sr)
            let a = lowCut.process(low.process(x)) * exp(-t / body)
            let b = highCut.process(high.process(x)) * (exp(-t / splash) + 0.39 * exp(-t / shimmer))
            return 0.08 * a + b
        }
    }

    /// A sine that drops a little in pitch, over noise low-passed at `dull` Hz that lasts longer.
    private static func tom(_ pitch: Double, _ seconds: Double, drop: Double, sweep: Double, decay: Double,
                            noise level: Double, dull: Double, _ sr: Double) -> [Double] {
        var phase = 0.0
        var noise = Synth.Noise()
        var lp = Biquad(.lowPass, dull, q: 0.7, sampleRate: sr)
        return make(seconds, sr) { t in
            phase += 2 * .pi * pitch * (1 + drop * exp(-t / sweep)) / sr
            return sin(phase) * exp(-t / decay) + level * lp.process(noise.next()) * exp(-t / 0.14)
        }
    }

    /// Two squares through a band-pass, with a hard first knock and a quieter ring.
    private static func cowbell(_ sr: Double) -> [Double] {
        var bp = Biquad(.bandPass, 1_140, q: 4, sampleRate: sr)
        return make(0.9, sr) { t in
            let x = 0.45 * square(558, t, sr) + square(824, t, sr)
            return bp.process(x) * (0.84 * exp(-t / 0.0097) + 0.16 * exp(-t / 0.11))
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

    /// The metal of the hats and cymbals: six squares out of tune with each other, at the
    /// machine's frequencies (the last two are the ones its trimmers set, as the cowbell's).
    private static func squares(_ t: Double, _ sr: Double) -> Double {
        var sum = 0.0
        for f in [205.3, 304.4, 369.6, 522.7, 558, 824] { sum += square(f, t, sr) }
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

    /// A two-pole filter (RBJ cookbook). The band-pass has 0 dB at its centre.
    private struct Biquad {
        enum Kind { case lowPass, highPass, bandPass }

        private let b0, b1, b2, a1, a2: Double
        private var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

        init(_ kind: Kind, _ f: Double, q: Double, sampleRate: Double) {
            let w = 2 * .pi * f / sampleRate
            let alpha = sin(w) / (2 * q)
            let c = cos(w)
            let b: (Double, Double, Double)
            switch kind {
            case .lowPass: b = ((1 - c) / 2, 1 - c, (1 - c) / 2)
            case .highPass: b = ((1 + c) / 2, -(1 + c), (1 + c) / 2)
            case .bandPass: b = (alpha, 0, -alpha)
            }
            let a0 = 1 + alpha
            (b0, b1, b2) = (b.0 / a0, b.1 / a0, b.2 / a0)
            (a1, a2) = (-2 * c / a0, (1 - alpha) / a0)
        }

        mutating func process(_ x: Double) -> Double {
            let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            (x2, x1, y2, y1) = (x1, x, y1, y)
            return y
        }
    }
}
