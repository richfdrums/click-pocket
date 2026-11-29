import Testing
@testable import ClickPocket

struct GapTests {
    private func run(_ pattern: Pattern, gap: Gap, frames: Int) -> [Int64] {
        let sequencer = Sequencer(sampleRate: 48_000, bank: SoundBank(sampleRate: 48_000))
        var hits: [Int64] = []
        sequencer.onHit = { frame, _ in hits.append(frame) }
        sequencer.reset()
        sequencer.setTempo(120)
        sequencer.setGap(gap)
        sequencer.setPattern(pattern)
        let buffer = UnsafeMutablePointer<Float>.allocate(capacity: 512)
        defer { buffer.deallocate() }
        var done = 0
        while done < frames {
            let n = min(512, frames - done)
            sequencer.render(frameCount: n, hostTime: 1, into: buffer)
            done += n
        }
        return hits
    }

    @Test func silentBarsFollowTheCount() {
        let gap = Gap(isOn: true, playBars: 1, muteBars: 2)
        #expect((0..<7).map { gap.isSilent(bar: $0) } == [false, true, true, false, true, true, false])
        #expect(!Gap(isOn: false, playBars: 1, muteBars: 2).isSilent(bar: 1))
    }

    @Test func playsOneBarThenMutesOne() {
        // 4/4 at 120 BPM: a bar is 96000 frames, a beat 24000.
        let hits = run(BasicClick().pattern(), gap: Gap(isOn: true, playBars: 1, muteBars: 1), frames: 96_000 * 4)
        let beats: [Int64] = [0, 24_000, 48_000, 72_000]
        #expect(hits == beats + beats.map { $0 + 192_000 })
    }

    @Test func aTwoBarPatternCountsBarsNotCycles() {
        // One cycle is two bars of four beats: the gap silences its second bar.
        let events = (0..<8).map { Pattern.Event(offset: Double($0), sound: .click, gain: 1) }
        let hits = run(Pattern(length: 8, barLength: 4, events: events), gap: Gap(isOn: true, playBars: 1, muteBars: 1),
                       frames: 96_000 * 4)
        let beats: [Int64] = [0, 24_000, 48_000, 72_000]
        #expect(hits == beats + beats.map { $0 + 192_000 })
    }

    @Test func positionKnowsTheBarAndWhetherItsSilent() {
        let head = Sequencer.Playhead(hostTime: 1, pulse: 0, cycleStart: 0, cycleFirstBar: 0, cycleLength: 8, barLength: 4,
                                      gap: Gap(isOn: true, playBars: 1, muteBars: 1), pulsesPerSecond: 2, running: true)
        #expect(head.position(at: 2.5) == (0, 2.5, false))
        #expect(head.position(at: 5) == (1, 1, true))
        #expect(head.position(at: 9) == (2, 1, false))  // into the next cycle
    }
}
