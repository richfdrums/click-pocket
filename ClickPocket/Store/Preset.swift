import Foundation

/// Everything that makes the click sound the way it does: the mode, tempo, the basic click,
/// the groove (with its pads' sounds and volumes) and the gap click. A preset saves one; the
/// app saves the one in use as it changes, and opens on it.
struct Setup: Codable, Equatable {
    var mode = AppModel.Mode.click
    var bpm = 100
    var click = BasicClick()
    var groove = Groove()
    var gap = Gap()

    /// "120 BPM · 7/8 · Groove"
    var summary: String {
        let meter = mode == .click ? click.meter : groove.meter
        return "\(bpm) BPM · \(meter) · \(mode.title)"
    }

    /// A setup read from a file, with any part that doesn't hang together (written by another
    /// version, or edited by hand) put back to its default rather than played wrong.
    func checked() -> Setup {
        var s = self
        s.bpm = min(max(bpm, AppModel.tempoRange.lowerBound), AppModel.tempoRange.upperBound)
        if !click.isConsistent { s.click = BasicClick() }
        if !groove.isConsistent { s.groove = Groove() }
        s.gap.playBars = min(max(gap.playBars, Gap.barRange.lowerBound), Gap.barRange.upperBound)
        s.gap.muteBars = min(max(gap.muteBars, Gap.barRange.lowerBound), Gap.barRange.upperBound)
        return s
    }
}

struct Preset: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var setup: Setup
    var modified = Date()
}
