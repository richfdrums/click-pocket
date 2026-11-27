import Foundation

/// Every sound, all synthesized (`Synth`): click sounds for the basic click, and a drum kit for
/// the groove pad. Any pad or click voice can use any of them.
enum SoundID: String, Codable, CaseIterable, Identifiable {
    // Click sounds.
    case woodblockHigh, woodblock, beepHigh, beep, rim, cowbell, hihat, click
    // Drums.
    case kick, snare, clap, hatClosed, hatOpen, tomHigh, tomLow, ride, crash, shaker

    var id: String { rawValue }

    static var clickSounds: [SoundID] { [.woodblockHigh, .woodblock, .beepHigh, .beep, .rim, .cowbell, .hihat, .click] }
    static var drums: [SoundID] { [.kick, .snare, .clap, .hatClosed, .hatOpen, .tomHigh, .tomLow, .ride, .crash, .shaker] }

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
        case .kick: return "Kick"
        case .snare: return "Snare"
        case .clap: return "Clap"
        case .hatClosed: return "Closed hi-hat"
        case .hatOpen: return "Open hi-hat"
        case .tomHigh: return "High tom"
        case .tomLow: return "Low tom"
        case .ride: return "Ride"
        case .crash: return "Crash"
        case .shaker: return "Shaker"
        }
    }

    /// For the groove grid's row labels.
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
        case .kick: return "Kick"
        case .snare: return "Snare"
        case .clap: return "Clap"
        case .hatClosed: return "HH"
        case .hatOpen: return "OH"
        case .tomHigh: return "Tom Hi"
        case .tomLow: return "Tom Lo"
        case .ride: return "Ride"
        case .crash: return "Crash"
        case .shaker: return "Shkr"
        }
    }

    /// Its slot in a SoundBank.
    var index: Int32 { Int32(Self.allCases.firstIndex(of: self)!) }
}
