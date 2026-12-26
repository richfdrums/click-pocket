import Testing
@testable import ClickPocket

/// The click's timing, driven the way the audio thread drives it: buffer by buffer.
struct SequencerTests {
    final class Recorder {
        var hits: [(frame: Int64, sound: Int32)] = []
        var frames: [Int64] { hits.map(\.frame) }
    }

    private func make(_ rate: Double = 48_000, bpm: Double, _ pattern: Pattern, bank: SoundBank? = nil) -> (Sequencer, Recorder) {
        let sequencer = Sequencer(sampleRate: rate, bank: bank ?? SoundBank(sampleRate: rate))
        let recorder = Recorder()
        sequencer.onHit = { frame, e in recorder.hits.append((frame, e.sound)) }
        sequencer.reset()
        sequencer.setTempo(bpm)
        sequencer.setPattern(pattern)
        return (sequencer, recorder)
    }

    private func render(_ sequencer: Sequencer, frames total: Int, chunk: Int = 512) {
        let buffer = UnsafeMutablePointer<Float>.allocate(capacity: chunk)
        defer { buffer.deallocate() }
        var done = 0
        while done < total {
            let n = min(chunk, total - done)
            sequencer.render(frameCount: n, hostTime: 1, into: buffer)
            done += n
        }
    }

    private func click(_ meter: Meter) -> BasicClick {
        var c = BasicClick()
        c.setMeter(meter)
        return c
    }

    @Test func tenMinutesOfQuartersLandOnExactFrames() {
        let (sequencer, recorder) = make(bpm: 120, BasicClick().pattern())
        render(sequencer, frames: 48_000 * 600)
        #expect(recorder.frames == (0..<1200).map { Int64($0) * 24_000 })
    }

    /// Stop shuts the audio down, so no buffer comes to say the click has stopped.
    @Test func playAgainForgetsWhereItWasUntilTheFirstBuffer() {
        let (sequencer, _) = make(bpm: 120, BasicClick().pattern())
        render(sequencer, frames: 60_000)
        #expect(sequencer.playhead.withLock { $0.running })
        sequencer.pause()
        sequencer.reset()
        #expect(!sequencer.playhead.withLock { $0.running })
        render(sequencer, frames: 512)
        #expect(sequencer.playhead.withLock { $0.running && $0.pulse == 0 })
    }

    @Test func oddBufferSizesDontMoveHits() {
        let (sequencer, recorder) = make(44_100, bpm: 100, BasicClick().pattern())
        render(sequencer, frames: 44_100 * 60, chunk: 37)
        #expect(recorder.frames == (0..<100).map { Int64($0) * 26_460 })
    }

    @Test func aTempoThatDoesntDivideTheRateDoesntDrift() {
        let (sequencer, recorder) = make(bpm: 133, click(Meter(7, 8)).pattern())
        render(sequencer, frames: 48_000 * 600, chunk: 441)
        let interval = 48_000.0 * 60 / 133
        #expect(recorder.hits.count == 1330)
        for (k, frame) in recorder.frames.enumerated() {
            #expect(abs(Double(frame) - Double(k) * interval) < 1)
        }
    }

    @Test func aTempoChangeTakesEffectFromWhereItHappens() {
        let (sequencer, recorder) = make(bpm: 120, BasicClick().pattern())
        render(sequencer, frames: 30_000, chunk: 500)  // hits at 0 and 24000; pulse 1.25 now
        sequencer.setTempo(60)
        render(sequencer, frames: 90_000, chunk: 500)
        // The rest of pulse 2 (0.75 pulse) at 60 BPM is 36000 frames, then 48000 a pulse.
        #expect(recorder.frames == [0, 24_000, 66_000, 114_000])
    }

    @Test func aNewMeterWaitsForTheBarToEnd() {
        let bank = SoundBank(sampleRate: 48_000)
        let (sequencer, recorder) = make(bpm: 120, BasicClick().pattern(), bank: bank)
        render(sequencer, frames: 30_000, chunk: 500)
        sequencer.setPattern(click(Meter(3, 4)).pattern())
        render(sequencer, frames: 200_000 - 30_000, chunk: 500)
        let accent = bank.resolve(.woodblockHigh, velocity: nil).slot
        #expect(recorder.frames == [0, 24_000, 48_000, 72_000, 96_000, 120_000, 144_000, 168_000, 192_000])
        #expect(recorder.hits.filter { $0.sound == accent }.map(\.frame) == [0, 96_000, 168_000])
    }

    @Test func aSameLengthChangeTakesEffectAtOnceWithoutReplaying() {
        var muted = BasicClick()
        muted.cycleLevel(at: 1); muted.cycleLevel(at: 1)  // beat 2: normal → ghost → mute
        var ghost3 = BasicClick()
        ghost3.cycleLevel(at: 2)  // beat 3: normal → ghost

        // Changed just before beat 2 is due: beat 2 follows the new pattern.
        let (a, ra) = make(bpm: 120, BasicClick().pattern())
        render(a, frames: 24_000, chunk: 500)
        a.setPattern(muted.pattern())
        render(a, frames: 72_000, chunk: 500)
        #expect(ra.frames == [0, 48_000, 72_000])

        // Changed just after beat 2 played: it isn't played again.
        let (b, rb) = make(bpm: 120, BasicClick().pattern())
        render(b, frames: 24_001, chunk: 500)
        b.setPattern(ghost3.pattern())
        render(b, frames: 72_000 - 1, chunk: 500)
        #expect(rb.frames == [0, 24_000, 48_000, 72_000])
    }

    @Test func swungEighthsFallOnTheSwing() {
        var c = BasicClick()
        c.setSubdivision(.two)
        c.swing = 2.0 / 3
        let (sequencer, recorder) = make(bpm: 120, c.pattern())
        render(sequencer, frames: 48_000)
        #expect(recorder.frames == [0, 16_000, 24_000, 40_000])
    }

    @Test func everySoundLoadsAndIsInRange() {
        let bank = SoundBank(sampleRate: 48_000)
        #expect(SoundCatalog.builtIn.filter { $0.section == .kit }.count >= 10)
        #expect(SoundCatalog.builtIn.filter { $0.section == .percussion }.count >= 20)
        for info in SoundCatalog.builtIn + SoundCatalog.kitSounds {
            for v in Groove.Velocity.allCases {
                let r = bank.resolve(info.id, velocity: v)
                #expect(r.gain > 0, "\(info.id.rawValue)")
                for take in 0..<Int(r.takes) {
                    let samples = bank.table[Int(r.slot) + take]
                    #expect(samples.count > 100, "\(info.id.rawValue)")
                    #expect(samples.allSatisfy { $0.isFinite && abs($0) <= 1 }, "\(info.id.rawValue)")
                }
            }
        }
    }

    @Test func aSampleDecodesAt44100Too() {
        let bank = SoundBank(sampleRate: 44_100), native = SoundBank(sampleRate: 48_000)
        let at44 = bank.table[Int(bank.resolve(.kick, velocity: .hard).slot)].count
        // The kick's files are 48 kHz: the same length of time at either rate.
        let at48 = native.table[Int(native.resolve(.kick, velocity: .hard).slot)].count
        #expect(at48 > 10_000)
        #expect(abs(Double(at44) / 44_100 - Double(at48) / 48_000) < 0.01)
    }

    @Test func velocityPicksTheLayer() {
        let bank = SoundBank(sampleRate: 48_000)
        let soft = bank.resolve(.snare, velocity: .soft), medium = bank.resolve(.snare, velocity: .medium)
        let hard = bank.resolve(.snare, velocity: .hard)
        #expect(soft.slot < medium.slot && medium.slot < hard.slot)
        #expect(bank.resolve(.snare, velocity: nil) == hard)
        // One layer: velocity is gain.
        let beep = bank.resolve(.beep, velocity: .soft)
        #expect(beep.takes == 1 && beep.gain == Groove.Velocity.soft.gain)
    }

    @Test func aMissingSoundIsSilent() {
        let bank = SoundBank(sampleRate: 48_000)
        let r = bank.resolve(.user("Nope/missing.wav"), velocity: .hard)
        #expect(r.slot == 0 && r.gain == 0)
    }

    @Test func takesPlayInTurn() {
        let bank = SoundBank(sampleRate: 48_000)
        let shaker = SoundID("perc.shaker")
        var pattern = Pattern(length: 1, events: [.init(offset: 0, sound: shaker, gain: 1, velocity: .hard)])
        pattern.barLength = 1
        let (sequencer, _) = make(bpm: 120, pattern, bank: bank)
        render(sequencer, frames: 24_000 * 4)
        let r = bank.resolve(shaker, velocity: .hard)
        #expect(r.takes == 4)
        #expect(bank.turns[Int(r.slot)] == 4)
    }
}

struct TransportTests {
    @Test func stoppedPlaysNoPatternButPadsStillSound() {
        let sequencer = Sequencer(sampleRate: 48_000, bank: SoundBank(sampleRate: 48_000))
        var hits = 0
        sequencer.onHit = { _, _ in hits += 1 }
        sequencer.setTempo(120)
        sequencer.setPattern(BasicClick().pattern())
        sequencer.pause()
        let buffer = UnsafeMutablePointer<Float>.allocate(capacity: 512)
        defer { buffer.deallocate() }
        sequencer.render(frameCount: 512, hostTime: 1, into: buffer)
        #expect(hits == 0)
        #expect((0..<512).allSatisfy { buffer[$0] == 0 })
        sequencer.trigger(.kick, velocity: .hard, gain: 1)
        sequencer.render(frameCount: 512, hostTime: 1, into: buffer)
        #expect(hits == 0)
        #expect((0..<512).contains { buffer[$0] != 0 })
    }

    @Test func stopWinsOverAPlayNotYetPickedUp() {
        let sequencer = Sequencer(sampleRate: 48_000, bank: SoundBank(sampleRate: 48_000))
        var hits = 0
        sequencer.onHit = { _, _ in hits += 1 }
        sequencer.setTempo(120)
        sequencer.setPattern(BasicClick().pattern())
        sequencer.reset()
        sequencer.pause()
        let buffer = UnsafeMutablePointer<Float>.allocate(capacity: 512)
        defer { buffer.deallocate() }
        sequencer.render(frameCount: 512, hostTime: 1, into: buffer)
        #expect(hits == 0)
    }
}

/// Hi-hats choke: closing the hats stops an open one ringing.
struct ChokeTests {
    let rate = 48_000.0
    let open = SoundID(Synth.Kind.hatOpen)  // 0.6 s: 28,800 frames
    let closed = SoundID(Synth.Kind.hatClosed)  // 0.12 s: 5,760 frames

    /// Plays `events` (a 2-pulse cycle) at 120 BPM, 24,000 frames a pulse, and returns the mix.
    private func output(_ events: [Pattern.Event], frames: Int) -> [Float] {
        let sequencer = Sequencer(sampleRate: rate, bank: SoundBank(sampleRate: rate))
        sequencer.reset()
        sequencer.setTempo(120)
        sequencer.setPattern(Pattern(length: 2, events: events))
        return render(sequencer, frames: frames)
    }

    private func render(_ sequencer: Sequencer, frames: Int) -> [Float] {
        var out: [Float] = []
        let buffer = UnsafeMutablePointer<Float>.allocate(capacity: 512)
        defer { buffer.deallocate() }
        while out.count < frames {
            let n = min(512, frames - out.count)
            sequencer.render(frameCount: n, hostTime: 1, into: buffer)
            out += UnsafeBufferPointer(start: buffer, count: n)
        }
        return out
    }

    private func hit(_ sound: SoundID, at offset: Double, choke: Int32) -> Pattern.Event {
        .init(offset: offset, sound: sound, gain: 1, velocity: .hard, choke: choke)
    }

    @Test func theHatsAreOneGroupAndOtherSoundsNone() {
        #expect(SoundID.hatOpen.chokeGroup == 1)
        #expect(SoundID.hatClosed.chokeGroup == 1)
        #expect(SoundID("kit.hatPedal").chokeGroup == 1)
        #expect(open.chokeGroup == 1)
        #expect(SoundID.snare.chokeGroup == 0)
        #expect(SoundID.hihat.chokeGroup == 0)  // the click's hi-hat tick
    }

    @Test func aGrooveHitTakesItsSoundsChokeGroup() {
        // The default beat: kick, snare and 8th-note closed hats.
        let events = Groove().pattern().events
        #expect(events.filter { $0.sound == .hatClosed }.count == 8)
        #expect(events.allSatisfy { $0.choke == ($0.sound == .hatClosed ? 1 : 0) })
    }

    @Test func aClosedHatStopsAnOpenOneRinging() {
        // Closed at 6,000 frames, over by 11,760; the open hat fades out as it starts.
        let out = output([hit(open, at: 0, choke: 1), hit(closed, at: 0.25, choke: 1)], frames: 30_000)
        #expect(out[1000..<5000].contains { $0 != 0 })
        #expect(out[12_000..<30_000].allSatisfy { $0 == 0 })
    }

    @Test func withoutAChokeGroupTheOpenHatRingsOn() {
        let out = output([hit(open, at: 0, choke: 0), hit(closed, at: 0.25, choke: 0)], frames: 30_000)
        #expect(out[12_000..<28_000].contains { $0 != 0 })
    }

    @Test func aNewOpenHatCutsOffTheLastOne() {
        // Once the first has faded (by 6,384 frames), the mix is the second open hat alone.
        let both = output([hit(open, at: 0, choke: 1), hit(open, at: 0.25, choke: 1)], frames: 30_000)
        let second = output([hit(open, at: 0.25, choke: 1)], frames: 30_000)
        #expect(both[1000..<5000].contains { $0 != 0 })
        #expect(both[7000..<30_000].elementsEqual(second[7000..<30_000]))
    }

    @Test func padHitsChokeToo() {
        let sequencer = Sequencer(sampleRate: rate, bank: SoundBank(sampleRate: rate))
        sequencer.trigger(open, velocity: .hard, gain: 1, choke: 1)
        _ = render(sequencer, frames: 2048)
        sequencer.trigger(closed, velocity: .hard, gain: 1, choke: 1)
        let out = render(sequencer, frames: 20_000)
        #expect(out[6000..<20_000].allSatisfy { $0 == 0 })
    }
}
