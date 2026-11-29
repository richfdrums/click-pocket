import Foundation

/// How a pulse sounds in the basic click.
enum BeatLevel: String, Codable, CaseIterable {
    case accent, normal, ghost, mute

    /// Tapping a beat steps through the levels in this order.
    var next: BeatLevel {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }
}

/// A sound and its volume (0...1).
struct ClickVoice: Codable, Hashable {
    var sound: SoundID
    var volume: Double
}

/// The plain click's settings. The engine doesn't play these directly: `pattern()` turns them
/// into the same kind of Pattern the groove pad makes.
struct BasicClick: Codable, Equatable {
    private(set) var meter = Meter(4, 4)
    /// Group sizes for a /8 or /16 meter; empty otherwise.
    private(set) var grouping: [Int] = []
    /// One per pulse.
    private(set) var levels: [BeatLevel] = BasicClick.defaultLevels(Meter(4, 4), [])
    private(set) var subdivision: Subdivision = .none
    /// Where the off-beat step falls, as a fraction of its pair: 0.5 is straight, 2/3 is triplet swing.
    var swing = 0.5
    var accent = ClickVoice(sound: .woodblockHigh, volume: 1)
    /// Normal beats, and ghost beats at `ghostGain` of its volume.
    var beat = ClickVoice(sound: .woodblock, volume: 0.8)
    var subdivisionVoice = ClickVoice(sound: .hihat, volume: 0.6)

    static let swingRange = 0.5...0.75

    /// Whether its parts agree (as read from a file): a valid meter, a beat level per pulse, a
    /// grouping the meter has, a subdivision it offers, and swing in range.
    var isConsistent: Bool {
        Meter.beatRange.contains(meter.beats) && Meter.units.contains(meter.unit)
            && levels.count == meter.beats
            && (grouping == meter.defaultGrouping || meter.groupings.contains(grouping))
            && Subdivision.options(for: meter).contains(subdivision)
            && Self.swingRange.contains(swing)
            && [accent, beat, subdivisionVoice].allSatisfy { (0...1).contains($0.volume) }
    }
    static let ghostGain = 0.35

    /// A new meter resets the grouping and accents to its defaults, and turns off a subdivision
    /// it doesn't offer.
    mutating func setMeter(_ new: Meter) {
        guard new != meter else { return }
        meter = new
        grouping = new.defaultGrouping
        levels = Self.defaultLevels(new, grouping)
        if !Subdivision.options(for: new).contains(subdivision) { subdivision = .none }
    }

    mutating func setGrouping(_ new: [Int]) {
        guard new != grouping, meter.groupings.contains(new) else { return }
        grouping = new
        levels = Self.defaultLevels(meter, new)
    }

    mutating func setSubdivision(_ new: Subdivision) {
        guard Subdivision.options(for: meter).contains(new) else { return }
        subdivision = new
    }

    mutating func cycleLevel(at pulse: Int) {
        guard levels.indices.contains(pulse) else { return }
        levels[pulse] = levels[pulse].next
    }

    /// The pulses that start a group (0 included).
    var groupStarts: Set<Int> { Self.starts(of: grouping) }

    /// Beat 1 accented. In a grouped meter the other group starts are normal and the pulses
    /// inside a group are ghosts, so 2+2+3 sounds like 2+2+3.
    static func defaultLevels(_ meter: Meter, _ grouping: [Int]) -> [BeatLevel] {
        let starts = starts(of: grouping)
        return (0..<meter.beats).map { pulse in
            if pulse == 0 { return .accent }
            if meter.isGrouped { return starts.contains(pulse) ? .normal : .ghost }
            return .normal
        }
    }

    private static func starts(of grouping: [Int]) -> Set<Int> {
        var starts: Set<Int> = [0]
        var sum = 0
        for size in grouping.dropLast() {
            sum += size
            starts.insert(sum)
        }
        return starts
    }

    func pattern() -> Pattern {
        var events: [Pattern.Event] = []
        let steps = subdivision.stepsPerPulse
        let swing = subdivision.swings ? swing : 0.5
        for pulse in 0..<meter.beats {
            let at = Double(pulse)
            switch levels[pulse] {
            case .accent: events.append(.init(offset: at, sound: accent.sound, gain: Float(accent.volume)))
            case .normal: events.append(.init(offset: at, sound: beat.sound, gain: Float(beat.volume)))
            case .ghost: events.append(.init(offset: at, sound: beat.sound, gain: Float(beat.volume * Self.ghostGain)))
            case .mute: break
            }
            for step in 1..<steps {
                events.append(.init(offset: at + Steps.offset(step, of: steps, swing: swing), sound: subdivisionVoice.sound,
                                    gain: Float(subdivisionVoice.volume)))
            }
        }
        return Pattern(length: Double(meter.beats), events: events.sorted { $0.offset < $1.offset })
    }
}

/// Where steps fall within a pulse, shared by the basic click and the groove pad.
enum Steps {
    /// Step `step` (0..<steps) of a pulse split into `steps`, as a fraction of the pulse. Swing
    /// delays every second step: the 8th after the beat, or the 2nd and 4th 16ths, each within
    /// its own 8th. 1 or 3 steps don't swing.
    static func offset(_ step: Int, of steps: Int, swing: Double) -> Double {
        switch steps {
        case 2: return step == 0 ? 0 : swing
        case 4: return [0, swing * 0.5, 0.5, 0.5 + swing * 0.5][step]
        default: return Double(step) / Double(steps)
        }
    }

    static func swings(_ steps: Int) -> Bool { steps == 2 || steps == 4 }
}
