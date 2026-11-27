import Foundation

/// What the engine plays: one cycle of hits, `length` pulses long, repeated. The basic click
/// compiles to one (`BasicClick.pattern()`), and so will the groove pad.
struct Pattern: Equatable {
    struct Event: Equatable {
        /// Pulses from the start of the cycle.
        var offset: Double
        var sound: SoundID
        /// Linear, 0...1, with the voice's volume already applied.
        var gain: Float
    }

    var length: Double
    /// Sorted by offset.
    var events: [Event]
}
