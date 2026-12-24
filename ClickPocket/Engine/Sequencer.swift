import Foundation
import Synchronization

/// A hit as the render thread sees it.
struct RenderEvent {
    var offset: Double
    /// The sound's first slot in the SoundBank, and how many takes follow it.
    var sound: Int32
    var takes: Int32 = 1
    var gain: Float
    /// Its choke group: it cuts off the voices of the group still sounding. 0 is none.
    var choke: Int32 = 0
}

/// The click's timing and mixing, kept apart from the audio hardware so tests can drive it.
///
/// `setTempo`, `setPattern` and `reset` are for the main thread. Everything else runs on the
/// audio render thread, which must never wait: no allocation, no locks it can block on (it only
/// *tries* the `pending` lock and picks changes up on a later buffer if it's busy), and no Swift
/// arrays or class references in the loop.
///
/// Timing is exact to the frame and doesn't drift: a hit's frame is computed from the pulse
/// where the current tempo began, not by adding up buffer lengths.
final class Sequencer: @unchecked Sendable {
    /// Where the click was at the start of the last buffer rendered, for the UI.
    struct Playhead {
        var hostTime: UInt64 = 0
        var pulse = 0.0
        var cycleStart = 0.0
        /// The bar the cycle playing began on, counted from Play.
        var cycleFirstBar = 0
        var cycleLength = 1.0
        var barLength = 1.0
        var gap = Gap()
        var pulsesPerSecond = 0.0
        var running = false

        /// Where `pulse` (on the same clock as `self.pulse`) falls: its bar, counted from Play,
        /// the pulse within that bar, and whether the gap click silences the bar.
        func position(at pulse: Double) -> (bar: Int, pulseInBar: Double, silent: Bool) {
            let rel = pulse - cycleStart
            let cycles = (rel / cycleLength).rounded(.down)
            let inCycle = rel - cycles * cycleLength
            let barInCycle = min((inCycle / barLength).rounded(.down), (cycleLength / barLength).rounded() - 1)
            let barsPerCycle = Int((cycleLength / barLength).rounded())
            let bar = cycleFirstBar + Int(cycles) * barsPerCycle + Int(barInCycle)
            return (bar, inCycle - barInCycle * barLength, gap.isSilent(bar: bar))
        }
    }

    let sampleRate: Double
    let playhead = Mutex(Playhead())
    /// Tests only: each hit's frame as it's scheduled.
    var onHit: ((Int64, RenderEvent) -> Void)?

    static let maxVoices = 64
    static let maxShots = 16
    /// How long a choked voice takes to fade out: quick, but not so quick it clicks.
    static let chokeFade = 0.008

    private struct Cycle: @unchecked Sendable {
        var events: UnsafeBufferPointer<RenderEvent>
        var length: Double
        var barLength: Double
        var generation: Int
    }

    private struct Pending: @unchecked Sendable {
        var reset = false
        var pulsesPerFrame: Double?
        var cycle: Cycle?
        var gap: Gap?
        var transport: Bool?
        var shotCount = 0
    }

    private struct Voice {
        var sound: Int32
        var position: Int
        var gain: Float
        var delay: Int
        var choke: Int32
        /// Frames from the start of the next buffer until a choke starts fading it; Int.max if
        /// it isn't choked.
        var chokeIn = Int.max
        /// Frames of the fade left.
        var fadeLeft: Int
    }

    /// Owns a pattern's events while the render thread may read them.
    private final class Snapshot {
        let buffer: UnsafeMutableBufferPointer<RenderEvent>
        let count: Int
        init(_ events: [Pattern.Event], bank: SoundBank) {
            count = events.count
            buffer = .allocate(capacity: max(count, 1))
            for (i, e) in events.enumerated() {
                let r = bank.resolve(e.sound, velocity: e.velocity)
                (buffer.baseAddress! + i).initialize(to: RenderEvent(offset: e.offset, sound: r.slot, takes: r.takes,
                                                                    gain: e.gain * r.gain, choke: e.choke))
            }
        }
        deinit { buffer.deallocate() }
    }

    // Shared.
    private let pending = Mutex(Pending())
    /// The oldest pattern generation the render thread may still read. Older ones are freed.
    private let oldestInUse = Atomic<Int>(0)

    // Main thread.
    private let bank: SoundBank
    private var snapshots: [Int: Snapshot] = [:]
    private var nextGeneration = 1

    // Render thread.
    private let sounds: UnsafeMutablePointer<UnsafeBufferPointer<Float>>
    private let turns: UnsafeMutablePointer<Int32>
    private var active: Cycle?
    /// A pattern of another length waits here for the bar to end.
    private var queued: Cycle?
    private var frame: Int64 = 0
    private var baseFrame: Int64 = 0
    private var basePulse = 0.0
    private var pulsesPerFrame = 0.0
    /// Where the cycle playing began, in pulses, and its first bar, counted from Play.
    private var cycleStart = 0.0
    private var cycleFirstBar = 0
    private var gap = Gap()
    private var nextIndex = 0
    private let voices: UnsafeMutablePointer<Voice>
    private var voiceCount = 0
    /// Whether the pattern plays. Off, only pad hits (`trigger`) sound.
    private var transport = false
    /// Pad hits waiting for the render thread (written under the `pending` lock), and its copy.
    private let shots: UnsafeMutablePointer<RenderEvent>
    private let shotsTaken: UnsafeMutablePointer<RenderEvent>
    private let fadeFrames: Int

    init(sampleRate: Double, bank: SoundBank) {
        self.sampleRate = sampleRate
        self.bank = bank
        fadeFrames = max(1, Int(sampleRate * Self.chokeFade))
        sounds = bank.table
        turns = bank.turns
        voices = .allocate(capacity: Self.maxVoices)
        shots = .allocate(capacity: Self.maxShots)
        shotsTaken = .allocate(capacity: Self.maxShots)
    }

    deinit {
        voices.deallocate()
        shots.deallocate()
        shotsTaken.deallocate()
    }

    // MARK: Main thread

    func setTempo(_ bpm: Double) {
        let ppf = bpm / 60 / sampleRate
        pending.withLock { $0.pulsesPerFrame = ppf }
    }

    /// Takes effect at once when it's as long as the pattern playing, else when the bar ends.
    func setPattern(_ pattern: Pattern) {
        precondition(pattern.length > 0)
        let oldest = oldestInUse.load(ordering: .acquiring)
        snapshots = snapshots.filter { $0.key >= oldest }
        let snapshot = Snapshot(pattern.events, bank: bank)
        let generation = nextGeneration
        nextGeneration += 1
        snapshots[generation] = snapshot
        let cycle = Cycle(events: UnsafeBufferPointer(start: snapshot.buffer.baseAddress, count: snapshot.count),
                          length: pattern.length, barLength: pattern.barLength, generation: generation)
        pending.withLock { $0.cycle = cycle }
    }

    func setGap(_ gap: Gap) {
        pending.withLock { $0.gap = gap }
    }

    /// Plays the pattern from the top of the bar, starting with the next buffer.
    func reset() {
        // Where it was before Stop says nothing about where it is now.
        playhead.withLock { $0.running = false }
        pending.withLock { $0.reset = true }
    }

    /// Stops the pattern; pad hits still sound.
    func pause() {
        pending.withLock {
            $0.transport = false
            $0.reset = false  // a Play not yet picked up doesn't happen
        }
    }

    /// Plays a sound at once, apart from the pattern: a pad being hit. `choke` is its choke
    /// group (0 for a sound being previewed).
    func trigger(_ sound: SoundID, velocity: Groove.Velocity?, gain: Float, choke: Int32 = 0) {
        let r = bank.resolve(sound, velocity: velocity)
        let event = RenderEvent(offset: 0, sound: r.slot, takes: r.takes, gain: gain * r.gain, choke: choke)
        pending.withLock { p in
            guard p.shotCount < Self.maxShots else { return }
            shots[p.shotCount] = event
            p.shotCount += 1
        }
    }

    // MARK: Render thread

    /// Renders `n` mono frames into `out`. `hostTime` is when the first of them plays.
    func render(frameCount n: Int, hostTime: UInt64, into out: UnsafeMutablePointer<Float>) {
        takePending()
        out.update(repeating: 0, count: n)
        let startPulse = pulse(at: frame)
        let startCycle = cycleStart
        let startBar = cycleFirstBar
        if transport, active != nil, pulsesPerFrame > 0 { schedule(until: frame + Int64(n)) }
        mix(n, into: out)
        let length = active?.length ?? 1
        let bar = active?.barLength ?? 1
        let running = transport && active != nil
        let pps = pulsesPerFrame * sampleRate
        let gap = gap
        _ = playhead.withLockIfAvailable {
            $0 = Playhead(hostTime: hostTime, pulse: startPulse, cycleStart: startCycle, cycleFirstBar: startBar,
                          cycleLength: length, barLength: bar, gap: gap, pulsesPerSecond: pps, running: running)
        }
        frame += Int64(n)
    }

    private func takePending() {
        let shots = shots, shotsTaken = shotsTaken
        guard let p = pending.withLockIfAvailable({ (p: inout Pending) -> Pending in
            let taken = p
            if p.shotCount > 0 { shotsTaken.update(from: shots, count: p.shotCount) }
            p = Pending()
            return taken
        }) else { return }
        for i in 0..<p.shotCount { start(shotsTaken[i], delay: 0) }
        if let t = p.transport { transport = t }
        if p.reset {
            transport = true
            frame = 0
            baseFrame = 0
            basePulse = 0
            cycleStart = 0
            cycleFirstBar = 0
            nextIndex = 0
            voiceCount = 0
            if let q = queued {
                active = q
                queued = nil
            }
        }
        if let ppf = p.pulsesPerFrame {
            basePulse = pulse(at: frame)
            baseFrame = frame
            pulsesPerFrame = ppf
        }
        if let g = p.gap { gap = g }
        if let c = p.cycle {
            if let a = active, !p.reset, queued != nil || a.length != c.length {
                queued = c
            } else {
                adopt(c)
            }
        }
        publishOldest()
    }

    private func adopt(_ c: Cycle) {
        active = c
        queued = nil
        // Pick up at the first hit not yet played. One that was played sits at least a frame
        // behind, so half a frame of slack can't replay it.
        let now = pulse(at: frame) - cycleStart - pulsesPerFrame / 2
        var i = 0
        while i < c.events.count && c.events[i].offset < now { i += 1 }
        nextIndex = i
    }

    private func publishOldest() {
        var oldest = Int.max
        if let a = active { oldest = a.generation }
        if let q = queued, q.generation < oldest { oldest = q.generation }
        if oldest != .max { oldestInUse.store(oldest, ordering: .releasing) }
    }

    private func pulse(at f: Int64) -> Double {
        basePulse + Double(f - baseFrame) * pulsesPerFrame
    }

    /// The first frame at or after `pulse`.
    private func frame(of pulse: Double) -> Int64 {
        baseFrame + Int64(((pulse - basePulse) / pulsesPerFrame - 1e-6).rounded(.up))
    }

    private func schedule(until end: Int64) {
        while let cycle = active {
            let isHit = nextIndex < cycle.events.count
            let target = cycleStart + (isHit ? cycle.events[nextIndex].offset : cycle.length)
            let f = frame(of: target)
            if f >= end { break }
            if isHit {
                let e = cycle.events[nextIndex]
                nextIndex += 1
                let barsPerCycle = Int((cycle.length / cycle.barLength).rounded())
                let bar = cycleFirstBar + min(Int(e.offset / cycle.barLength), barsPerCycle - 1)
                if gap.isSilent(bar: bar) { continue }
                let at = max(f, frame)
                start(e, delay: Int(at - frame))
                onHit?(at, e)
            } else {
                cycleStart += cycle.length
                cycleFirstBar += Int((cycle.length / cycle.barLength).rounded())
                nextIndex = 0
                if let q = queued {
                    active = q
                    queued = nil
                    publishOldest()
                }
            }
        }
    }

    private func start(_ e: RenderEvent, delay: Int) {
        guard e.gain > 0 else { return }
        var slot = e.sound
        if e.takes > 1 {
            slot += turns[Int(e.sound)] % e.takes
            turns[Int(e.sound)] &+= 1
        }
        if e.choke != 0 {
            for i in 0..<voiceCount where voices[i].choke == e.choke {
                voices[i].chokeIn = min(voices[i].chokeIn, delay)
            }
        }
        let voice = Voice(sound: slot, position: 0, gain: e.gain, delay: delay, choke: e.choke, fadeLeft: fadeFrames)
        if voiceCount < Self.maxVoices {
            voices[voiceCount] = voice
            voiceCount += 1
        } else {
            voices[0] = voice  // Full: drop one rather than allocate.
        }
    }

    private func mix(_ n: Int, into out: UnsafeMutablePointer<Float>) {
        let fadeStep = 1 / Float(fadeFrames)
        var i = 0
        while i < voiceCount {
            var v = voices[i]
            let samples = sounds[Int(v.sound)]
            var o = v.delay
            var p = v.position
            let plainEnd = min(n, v.chokeIn)
            while o < plainEnd && p < samples.count {
                out[o] += samples[p] * v.gain
                o += 1
                p += 1
            }
            // Choked: fade out from where the choke falls (or the voice starts, if later).
            while o < n && p < samples.count && v.fadeLeft > 0 {
                out[o] += samples[p] * v.gain * Float(v.fadeLeft) * fadeStep
                v.fadeLeft -= 1
                o += 1
                p += 1
            }
            if v.chokeIn != .max { v.chokeIn = max(0, v.chokeIn - n) }
            if p >= samples.count || v.fadeLeft == 0 {
                voiceCount -= 1
                voices[i] = voices[voiceCount]
                continue
            }
            v.position = p
            v.delay = 0
            voices[i] = v
            i += 1
        }
    }
}
