import Testing
@testable import ClickPocket

struct BasicClickTests {
    @Test func freshClickIsFourFourWithBeatOneAccented() {
        let c = BasicClick()
        #expect(c.meter == Meter(4, 4))
        #expect(c.levels == [.accent, .normal, .normal, .normal])
        let p = c.pattern()
        #expect(p.length == 4)
        #expect(p.events.map(\.offset) == [0, 1, 2, 3])
        #expect(p.events.map(\.sound) == [.woodblockHigh, .woodblock, .woodblock, .woodblock])
    }

    @Test func oddEighthMetersOfferEveryGrouping() {
        #expect(Meter(5, 8).groupings == [[2, 3], [3, 2]])
        #expect(Meter(7, 8).groupings == [[2, 2, 3], [2, 3, 2], [3, 2, 2]])
        #expect(Meter(9, 8).groupings.contains([3, 3, 3]))
        #expect(Meter(9, 8).groupings.contains([2, 2, 2, 3]))
        #expect(Meter(12, 8).groupings == [[3, 3, 3, 3]])
        #expect(Meter(6, 8).groupings == [[3, 3]])
        #expect(Meter(7, 4).groupings.isEmpty)
        for beats in Meter.beatRange {
            let m = Meter(beats, 8)
            #expect(m.groupings.contains(m.defaultGrouping), "\(m)")
            #expect(m.defaultGrouping.reduce(0, +) == beats, "\(m)")
        }
    }

    @Test func groupingSetsTheAccents() {
        var c = BasicClick()
        c.setMeter(Meter(7, 8))
        #expect(c.grouping == [2, 2, 3])
        #expect(c.levels == [.accent, .ghost, .normal, .ghost, .normal, .ghost, .ghost])
        c.setGrouping([3, 2, 2])
        #expect(c.levels == [.accent, .ghost, .ghost, .normal, .ghost, .normal, .ghost])
        c.setGrouping([4, 3])  // not a choice for 7/8
        #expect(c.grouping == [3, 2, 2])
    }

    @Test func eighthMetersOnlySubdivideIntoSixteenths() {
        #expect(Subdivision.options(for: Meter(7, 8)) == [.none, .two])
        #expect(Subdivision.two.label(in: Meter(7, 8)) == "16ths")
        #expect(Subdivision.two.label(in: Meter(4, 4)) == "8ths")
        #expect(Subdivision.options(for: Meter(4, 16)) == [.none])
        var c = BasicClick()
        c.setSubdivision(.three)
        c.setMeter(Meter(7, 8))
        #expect(c.subdivision == .none)
    }

    @Test func swingMovesOnlyTheOffSteps() {
        var c = BasicClick()
        c.swing = 0.6
        c.setSubdivision(.two)
        #expect(offsets(c, pulse: 0) == [0, 0.6])
        c.setSubdivision(.four)
        #expect(offsets(c, pulse: 0) == [0, 0.3, 0.5, 0.8])
        c.setSubdivision(.three)
        #expect(offsets(c, pulse: 0) == [0, 1.0 / 3, 2.0 / 3])
    }

    @Test func aMutedBeatStillGetsItsSubdivisions() {
        var c = BasicClick()
        c.setSubdivision(.two)
        for _ in 0..<2 { c.cycleLevel(at: 1) }  // normal → ghost → mute
        #expect(c.levels[1] == .mute)
        #expect(offsets(c, pulse: 1) == [1.5])
    }

    @Test func ghostsAreQuieterBeats() {
        var c = BasicClick()
        c.cycleLevel(at: 1)
        let e = c.pattern().events[1]
        #expect(c.levels[1] == .ghost)
        #expect(e.sound == c.beat.sound)
        #expect(abs(Double(e.gain) - c.beat.volume * BasicClick.ghostGain) < 1e-6)
    }

    private func offsets(_ c: BasicClick, pulse: Int) -> [Double] {
        c.pattern().events.map(\.offset).filter { $0 >= Double(pulse) && $0 < Double(pulse + 1) }
    }
}

struct TapTempoTests {
    @Test func averagesTheLastFourTaps() {
        var t = TapTempo()
        #expect(t.tap(at: 0, range: 20...300) == nil)
        #expect(t.tap(at: 0.5, range: 20...300) == 120)
        _ = t.tap(at: 1.0, range: 20...300)
        _ = t.tap(at: 1.5, range: 20...300)
        // Only the last 4 taps count: 1.0, 1.5, 2.0 and 2.6 average 0.533 s.
        #expect(t.tap(at: 2.0, range: 20...300) == 120)
        #expect(t.tap(at: 2.6, range: 20...300) == 113)
    }

    @Test func aLongPauseStartsOver() {
        var t = TapTempo()
        _ = t.tap(at: 0, range: 20...300)
        _ = t.tap(at: 0.5, range: 20...300)
        #expect(t.tap(at: 10, range: 20...300) == nil)
        #expect(t.tap(at: 11, range: 20...300) == 60)
    }

    @Test func staysInRange() {
        var t = TapTempo()
        _ = t.tap(at: 0, range: 20...300)
        #expect(t.tap(at: 0.05, range: 20...300) == 300)
    }
}
