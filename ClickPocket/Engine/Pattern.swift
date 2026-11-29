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
        /// A groove hit's velocity: it picks the sample's layer (SoundBank.resolve). A click
        /// voice has none.
        var velocity: Groove.Velocity? = nil
        /// The sound's choke group (`SoundID.chokeGroup`) for a groove hit; 0 for the click.
        var choke: Int32 = 0
    }

    var length: Double
    /// Pulses in one bar of the meter. A 2-bar groove's cycle is two of them; the gap click and
    /// the count go by bars, not cycles.
    var barLength: Double
    /// Sorted by offset.
    var events: [Event]

    init(length: Double, barLength: Double? = nil, events: [Event]) {
        self.length = length
        self.barLength = barLength ?? length
        self.events = events
    }
}

/// The gap click: play `playBars`, then silence for `muteBars`, over and over.
struct Gap: Codable, Equatable {
    var isOn = false
    var playBars = 2
    var muteBars = 2

    static let barRange = 1...16

    /// Whether bar `bar` (0 is the first after Play) is silent.
    func isSilent(bar: Int) -> Bool {
        guard isOn, playBars > 0, muteBars > 0 else { return false }
        let cycle = playBars + muteBars
        return ((bar % cycle) + cycle) % cycle >= playBars
    }
}
