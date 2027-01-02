import Foundation

/// A groove pad pattern: 6 pads, a grid of 1 or 2 bars at one resolution, a velocity per hit.
/// Like the basic click, it compiles to a Pattern for the engine.
struct Groove: Codable, Equatable {
    struct Pad: Codable, Equatable {
        var sound: SoundID
        var volume: Double
    }

    enum Velocity: Int, Codable, CaseIterable {
        case soft = 1, medium, hard

        /// For a sound with one layer, how loud each velocity plays it.
        var gain: Float {
            switch self {
            case .soft: return 0.4
            case .medium: return 0.7
            case .hard: return 1
            }
        }

        /// Tapping a step goes empty → hard → medium → soft → empty.
        static func after(_ v: Velocity?) -> Velocity? {
            switch v {
            case nil: return .hard
            case .hard: return .medium
            case .medium: return .soft
            case .soft: return nil
            }
        }
    }

    static let padCount = 6
    static let barChoices = [1, 2]

    private(set) var meter = Meter(4, 4)
    private(set) var bars = 1
    /// Steps per pulse: the grid's resolution, one for the whole pattern.
    private(set) var stepsPerPulse = 2
    var swing = 0.5
    /// The kit the drum pads play. Pads keep the same ids whatever it is.
    var kit = DrumKit.tight
    var pads: [Pad] = [
        Pad(sound: .kick, volume: 1), Pad(sound: .snare, volume: 0.9), Pad(sound: .hatClosed, volume: 0.7),
        Pad(sound: SoundID("perc.shaker"), volume: 0.6), Pad(sound: SoundID("perc.cowbell"), volume: 0.6),
        Pad(sound: SoundID("perc.conga"), volume: 0.8),
    ]
    /// [pad][step], every step of every bar.
    private(set) var hits: [[Velocity?]]

    /// A plain rock beat: kick on 1 and 3, snare on 2 and 4, 8th-note hats.
    init() {
        hits = Array(repeating: Array(repeating: nil, count: 8), count: Self.padCount)
        for step in 0..<8 { hits[2][step] = step % 2 == 0 ? .hard : .medium }
        hits[0][0] = .hard
        hits[0][4] = .hard
        hits[1][2] = .hard
        hits[1][6] = .hard
    }

    /// Written out because a file from before kits has no `kit`, and one from a newer version
    /// may name a kit this one doesn't have: both play Tight, with everything else kept.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        meter = try c.decode(Meter.self, forKey: .meter)
        bars = try c.decode(Int.self, forKey: .bars)
        stepsPerPulse = try c.decode(Int.self, forKey: .stepsPerPulse)
        swing = try c.decode(Double.self, forKey: .swing)
        kit = (try? c.decodeIfPresent(DrumKit.self, forKey: .kit)) ?? .tight
        pads = try c.decode([Pad].self, forKey: .pads)
        hits = try c.decode([[Velocity?]].self, forKey: .hits)
    }

    var stepsPerBar: Int { meter.beats * stepsPerPulse }

    /// Whether its parts agree (as read from a file): a valid meter, bars and resolution, a
    /// pad and a row of hits per pad, a hit slot per step, and swing in range.
    var isConsistent: Bool {
        Meter.beatRange.contains(meter.beats) && Meter.units.contains(meter.unit)
            && Self.barChoices.contains(bars) && Self.resolutions(for: meter).contains(stepsPerPulse)
            && pads.count == Self.padCount && pads.allSatisfy { (0...1).contains($0.volume) }
            && hits.count == Self.padCount && hits.allSatisfy { $0.count == stepCount }
            && BasicClick.swingRange.contains(swing)
    }
    var stepCount: Int { stepsPerBar * bars }
    var swings: Bool { Steps.swings(stepsPerPulse) }

    /// The resolutions a meter offers, in steps per pulse: 8ths, triplets or 16ths in /4
    /// (quarters, triplets or 8ths in /2); 8ths or 16ths in /8; 16ths in /16.
    static func resolutions(for meter: Meter) -> [Int] {
        switch meter.unit {
        case ...4: return [2, 3, 4]
        case 8: return [1, 2]
        default: return [1]
        }
    }

    static func resolutionLabel(_ steps: Int, in meter: Meter) -> String {
        if steps == 3 { return "Triplets" }
        switch meter.unit * steps {
        case 4: return "Quarters"
        case 8: return "8ths"
        case 16: return "16ths"
        default: return "32nds"
        }
    }

    // MARK: Editing

    func hit(pad: Int, step: Int) -> Velocity? { hits[pad][step] }

    mutating func cycle(pad: Int, step: Int) {
        hits[pad][step] = Velocity.after(hits[pad][step])
    }

    mutating func set(pad: Int, step: Int, _ velocity: Velocity?) {
        guard hits.indices.contains(pad), hits[pad].indices.contains(step) else { return }
        hits[pad][step] = velocity
    }

    mutating func clear(pad: Int) {
        hits[pad] = Array(repeating: nil, count: stepCount)
    }

    /// Hits keep their bar and pulse; ones past the new bar's end are dropped. A resolution the
    /// new meter doesn't offer becomes the nearest one it does.
    mutating func setMeter(_ new: Meter) {
        guard new != meter else { return }
        let options = Self.resolutions(for: new)
        let steps = options.min { abs($0 - stepsPerPulse) < abs($1 - stepsPerPulse) }!
        let oldPerBar = stepsPerBar
        let newPerBar = new.beats * stepsPerPulse
        hits = hits.map { row in
            (0..<(newPerBar * bars)).map { i in
                let (bar, s) = (i / newPerBar, i % newPerBar)
                return s < oldPerBar ? row[bar * oldPerBar + s] : nil
            }
        }
        meter = new
        setResolution(steps)
    }

    /// Going to 2 bars repeats bar 1; going back to 1 keeps bar 1.
    mutating func setBars(_ new: Int) {
        guard new != bars, Self.barChoices.contains(new) else { return }
        let perBar = stepsPerBar
        hits = hits.map { row in (0..<(perBar * new)).map { row[$0 % perBar] } }
        bars = new
    }

    /// Each hit moves to the nearest step of the new grid; two landing together keep the harder.
    mutating func setResolution(_ new: Int) {
        guard new != stepsPerPulse, Self.resolutions(for: meter).contains(new) else { return }
        let count = meter.beats * new * bars
        var moved: [[Velocity?]] = Array(repeating: Array(repeating: nil, count: count), count: hits.count)
        for (pad, row) in hits.enumerated() {
            for (step, v) in row.enumerated() {
                guard let v else { continue }
                let to = Int((Double(step) / Double(stepsPerPulse) * Double(new)).rounded()) % count
                if (moved[pad][to]?.rawValue ?? 0) < v.rawValue { moved[pad][to] = v }
            }
        }
        hits = moved
        stepsPerPulse = new
    }

    // MARK: Playing

    /// Where step `step` falls, in pulses from the start of the cycle, swing included.
    func offset(ofStep step: Int) -> Double {
        let pulse = step / stepsPerPulse
        return Double(pulse) + Steps.offset(step % stepsPerPulse, of: stepsPerPulse, swing: swings ? swing : 0.5)
    }

    /// The step nearest `pulse` (pulses from the start of the cycle), and how far ahead of
    /// `pulse` it is (negative when behind). The grid wraps: a hit just before the end lands on
    /// step 0, just ahead.
    func nearestStep(to pulse: Double) -> (step: Int, ahead: Double) {
        let length = Double(meter.beats * bars)
        var best = (step: 0, ahead: Double.infinity)
        for step in 0..<stepCount {
            var d = offset(ofStep: step) - pulse
            if d > length / 2 { d -= length }
            if d < -length / 2 { d += length }
            if abs(d) < abs(best.ahead) { best = (step, d) }
        }
        return best
    }

    /// What the pads play with `kit`.
    func sounds(in kit: DrumKit) -> [SoundID] { pads.map { kit.sound(for: $0.sound) } }

    /// Whether any pad is on a drum, which the kit then plays.
    var usesKitDrum: Bool { pads.contains { $0.sound.rawValue.hasPrefix("kit.") } }

    /// What's heard on choosing `kit` while stopped: its drums on the pads, in pad order, at
    /// each pad's volume. With none on a pad: kick, snare and closed hi-hat.
    func kitPreview(in kit: DrumKit) -> [(sound: SoundID, volume: Double)] {
        let drums = pads.filter { $0.sound.rawValue.hasPrefix("kit.") }.map { (kit.sound(for: $0.sound), $0.volume) }
        return drums.isEmpty ? [SoundID.kick, .snare, .hatClosed].map { (kit.sound(for: $0), 1) } : drums
    }

    /// The pattern with `sounding`'s drums: the groove's own kit, unless the engine hasn't
    /// loaded that one yet.
    func pattern(in sounding: DrumKit? = nil) -> Pattern {
        let sounds = sounds(in: sounding ?? kit)
        var events: [Pattern.Event] = []
        for (pad, row) in hits.enumerated() {
            for (step, v) in row.enumerated() {
                guard let v else { continue }
                events.append(.init(offset: offset(ofStep: step), sound: sounds[pad],
                                    gain: Float(pads[pad].volume), velocity: v, choke: sounds[pad].chokeGroup))
            }
        }
        let beats = Double(meter.beats)
        return Pattern(length: beats * Double(bars), barLength: beats, events: events.sorted { $0.offset < $1.offset })
    }
}
