import Foundation

/// Tap tempo: the average of the last 4 taps (3 intervals). A pause longer than `resetAfter`
/// starts over, long enough for 20 BPM's 3 s between taps.
struct TapTempo {
    static let taps = 4
    static let resetAfter: TimeInterval = 3.5

    private var times: [TimeInterval] = []

    /// The tempo once there are 2 taps, rounded and clamped to `range`.
    mutating func tap(at time: TimeInterval, range: ClosedRange<Int>) -> Int? {
        if let last = times.last, time - last > Self.resetAfter || time <= last { times = [] }
        times.append(time)
        if times.count > Self.taps { times.removeFirst() }
        guard times.count >= 2, let first = times.first, let last = times.last else { return nil }
        let interval = (last - first) / Double(times.count - 1)
        let bpm = Int((60 / interval).rounded())
        return min(max(bpm, range.lowerBound), range.upperBound)
    }
}
