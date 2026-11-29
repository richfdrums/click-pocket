import Testing
@testable import ClickPocket

struct GrooveTests {
    @Test func startsAsARockBeat() {
        let g = Groove()
        #expect(g.stepsPerBar == 8)
        let p = g.pattern()
        #expect(p.length == 4 && p.barLength == 4)
        #expect(p.events.filter { $0.sound == .kick }.map(\.offset) == [0, 2])
        #expect(p.events.filter { $0.sound == .snare }.map(\.offset) == [1, 3])
        #expect(p.events.filter { $0.sound == .hatClosed }.count == 8)
    }

    @Test func stepsCycleThroughVelocities() {
        var g = Groove()
        g.cycle(pad: 4, step: 0)
        #expect(g.hit(pad: 4, step: 0) == .hard)
        g.cycle(pad: 4, step: 0)
        g.cycle(pad: 4, step: 0)
        #expect(g.hit(pad: 4, step: 0) == .soft)
        g.cycle(pad: 4, step: 0)
        #expect(g.hit(pad: 4, step: 0) == nil)
    }

    @Test func twoBarsRepeatBarOneAndCountAsTwoBars() {
        var g = Groove()
        g.setBars(2)
        #expect(g.stepCount == 16)
        #expect(g.hit(pad: 0, step: 8) == .hard)  // kick on the 1 of bar 2
        let p = g.pattern()
        #expect(p.length == 8 && p.barLength == 4)
        g.setBars(1)
        #expect(g.stepCount == 8)
    }

    @Test func resolutionChangesMoveHitsToTheNearestStep() {
        var g = Groove()
        g.setResolution(4)
        #expect(g.stepsPerBar == 16)
        #expect(g.hit(pad: 1, step: 4) == .hard)  // snare on 2
        #expect(g.hit(pad: 2, step: 2) == .medium)  // the "and" of 1
        g.setResolution(3)
        #expect(g.hit(pad: 1, step: 3) == .hard)  // snare still on 2
    }

    @Test func aNewMeterKeepsBarsAndTrimsTheEnd() {
        var g = Groove()
        g.setMeter(Meter(3, 4))
        #expect(g.stepsPerBar == 6)
        #expect(g.pattern().events.filter { $0.sound == .snare }.map(\.offset) == [1])
        g.setMeter(Meter(7, 8))
        #expect(g.stepsPerPulse == 2)  // two steps per 8th: 16ths
        #expect(Groove.resolutions(for: Meter(7, 8)) == [1, 2])
    }

    @Test func swingMovesTheOffSteps() {
        var g = Groove()
        g.swing = 0.6
        #expect(g.offset(ofStep: 1) == 0.6)
        g.setResolution(4)
        #expect(g.offset(ofStep: 1) == 0.3)
        #expect(g.offset(ofStep: 3) == 0.8)
    }

    @Test func recordingQuantizesToTheNearestStepAndWraps() {
        let g = Groove()  // 8ths in 4/4
        #expect(g.nearestStep(to: 1.1).step == 2)
        #expect(abs(g.nearestStep(to: 1.1).ahead - -0.1) < 1e-9)
        #expect(g.nearestStep(to: 1.4).step == 3)
        #expect(g.nearestStep(to: 3.9).step == 0)  // just before the end: the next bar's 1
        #expect(abs(g.nearestStep(to: 3.9).ahead - 0.1) < 1e-9)
    }
}
