import Foundation

/// A drum of the kit. Pads and click voices save these as "kit.snare" and so on, whichever
/// kit plays them.
enum DrumPiece: String, CaseIterable, Sendable {
    case kick, snare, rimshot, crossStick, hatClosed, hatTight, hatHalf, hatOpen, hatPedal
    case tomHigh, tomMid, tomFloor, ride, rideBell, crash

    var isHat: Bool {
        switch self {
        case .hatClosed, .hatTight, .hatHalf, .hatOpen, .hatPedal: return true
        default: return false
        }
    }

    /// The id pads and voices save.
    var id: SoundID { SoundID("kit." + rawValue) }
}

/// The kits a groove can play its drums with. The raw values are saved in presets.
enum DrumKit: String, Codable, CaseIterable, Sendable {
    case tight, bap, jazz, modern
    case eightOhEight = "808"

    var name: String {
        switch self {
        case .tight: return "Tight"
        case .bap: return "Boom bap"
        case .jazz: return "Jazz"
        case .modern: return "Modern rock"
        case .eightOhEight: return "808"
        }
    }

    /// This kit's own id for `piece`, as in samples.json ("jazz.snare"). Tight's is the saved
    /// id itself: Tight is what "kit.*" plays wherever no kit is chosen.
    func ownID(_ piece: DrumPiece) -> SoundID {
        self == .tight ? piece.id : SoundID("\(rawValue).\(piece.rawValue)")
    }

    /// What a groove with this kit plays for `sound`: a drum becomes this kit's, anything else
    /// stays. A drum this build has no sound for in this kit stays too, so it plays Tight's.
    func sound(for sound: SoundID) -> SoundID {
        guard sound.rawValue.hasPrefix("kit."), let piece = sound.drumPiece else { return sound }
        let own = ownID(piece)
        return SoundCatalog.info(own) == nil ? sound : own
    }
}
