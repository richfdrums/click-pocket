import Foundation

/// A time signature: `beats` pulses of a 1/`unit` note in each bar. The click plays every pulse,
/// so the tempo counts pulses: 7/8 at 210 BPM is 210 eighth notes a minute.
struct Meter: Codable, Hashable, CustomStringConvertible {
    var beats: Int
    var unit: Int

    static let beatRange = 1...16
    static let units = [2, 4, 8, 16]
    /// The time signatures from the original notes, offered as shortcuts.
    static let common: [Meter] = [.init(4, 4), .init(3, 4), .init(5, 4), .init(5, 8), .init(6, 8), .init(7, 8), .init(12, 8)]

    init(_ beats: Int, _ unit: Int) {
        self.beats = beats
        self.unit = unit
    }

    var description: String { "\(beats)/\(unit)" }

    /// In /8 and /16 the pulses gather into groups of 2 and 3, and each group's start is stressed.
    var isGrouped: Bool { unit >= 8 }

    /// The groupings to choose from. An odd number of pulses (5 and up) offers every order of 2s
    /// and 3s that fills the bar (7: 2+2+3, 2+3+2, 3+2+2); anything else has only its default.
    var groupings: [[Int]] {
        guard isGrouped else { return [] }
        guard beats % 2 == 1, beats >= 5 else { return [defaultGrouping] }
        return Self.compositions(of: beats)
    }

    /// 3s when they fill the bar (6/8, 9/8, 12/8), else 2s, with one 3 last for an odd count.
    var defaultGrouping: [Int] {
        guard isGrouped else { return [] }
        if beats <= 3 { return [beats] }
        if beats % 3 == 0 { return Array(repeating: 3, count: beats / 3) }
        if beats % 2 == 0 { return Array(repeating: 2, count: beats / 2) }
        return Array(repeating: 2, count: (beats - 3) / 2) + [3]
    }

    private static func compositions(of n: Int) -> [[Int]] {
        if n == 0 { return [[]] }
        return [2, 3].filter { $0 <= n }.flatMap { part in compositions(of: n - part).map { [part] + $0 } }
    }
}

/// How many clicks each pulse is split into. The labels depend on the meter: two per pulse is
/// 8ths in 4/4 but 16ths in 7/8.
enum Subdivision: Int, Codable, CaseIterable, Identifiable {
    case none = 1, two = 2, three = 3, four = 4

    var id: Int { rawValue }
    var stepsPerPulse: Int { rawValue }
    /// Swing moves the off-beat steps of 2 or 4; triplets have nothing to swing.
    var swings: Bool { self == .two || self == .four }

    /// /2 and /4 get all of them. In /8 the click already plays every 8th, so only 16ths are
    /// offered, and /16 gets none.
    static func options(for meter: Meter) -> [Subdivision] {
        switch meter.unit {
        case ...4: return allCases
        case 8: return [.none, .two]
        default: return [.none]
        }
    }

    func label(in meter: Meter) -> String {
        switch self {
        case .none: return "Off"
        case .three: return "Triplets"
        case .two, .four:
            switch meter.unit * rawValue {
            case 4: return "Quarters"
            case 8: return "8ths"
            case 16: return "16ths"
            default: return "32nds"
            }
        }
    }
}
