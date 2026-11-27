import Foundation

/// The click sounds, all synthesized (`Synth`).
enum SoundID: String, Codable, CaseIterable, Identifiable {
    case woodblockHigh, woodblock, beepHigh, beep, rim, cowbell, hihat, click

    var id: String { rawValue }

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
        }
    }

    /// Its slot in a SoundBank.
    var index: Int32 { Int32(Self.allCases.firstIndex(of: self)!) }
}
