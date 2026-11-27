import Foundation
import Synchronization

/// A hit as the render thread sees it.
struct RenderEvent {
    var offset: Double
    var sound: Int32
    var gain: Float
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
        var barStart = 0.0
        var barLength = 1.0
        var pulsesPerSecond = 0.0
        var running = false
    }

    let sampleRate: Double
    let playhead = Mutex(Playhead())
    /// Tests only: each hit's frame as it's scheduled.
    var onHit: ((Int64, RenderEvent) -> Void)?

    static let maxVoices = 64

    private struct Cycle: @unchecked Sendable {
        var events: UnsafeBufferPointer<RenderEvent>
        var length: Double
        var generation: Int
    }

    private struct Pending: @unchecked Sendable {
        var reset = false
        var pulsesPerFrame: Double?
        var cycle: Cycle?
    }

    private struct Voice {
        var sound: Int32
        var position: Int
        var gain: Float
        var delay: Int
    }

    /// Owns a pattern's events while the render thread may read them.
    private final class Snapshot {
        let buffer: UnsafeMutableBufferPointer<RenderEvent>
        let count: Int
        init(_ events: [Pattern.Event]) {
            count = events.count
            buffer = .allocate(capacity: max(count, 1))
            for (i, e) in events.enumerated() {
                (buffer.baseAddress! + i).initialize(to: RenderEvent(offset: e.offset, sound: e.sound.index, gain: e.gain))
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
    private var active: Cycle?
    /// A pattern of another length waits here for the bar to end.
    private var queued: Cycle?
    private var frame: Int64 = 0
    private var baseFrame: Int64 = 0
    private var basePulse = 0.0
    private var pulsesPerFrame = 0.0
    private var barStart = 0.0
    private var nextIndex = 0
    private let voices: UnsafeMutablePointer<Voice>
    private var voiceCount = 0

    init(sampleRate: Double, bank: SoundBank) {
        self.sampleRate = sampleRate
        self.bank = bank
        sounds = bank.table
        voices = .allocate(capacity: Self.maxVoices)
    }

    deinit { voices.deallocate() }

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
        let snapshot = Snapshot(pattern.events)
        let generation = nextGeneration
        nextGeneration += 1
        snapshots[generation] = snapshot
        let cycle = Cycle(events: UnsafeBufferPointer(start: snapshot.buffer.baseAddress, count: snapshot.count),
                          length: pattern.length, generation: generation)
        pending.withLock { $0.cycle = cycle }
    }

    /// Back to the start of the bar, silent, for the next buffer.
    func reset() {
        pending.withLock { $0.reset = true }
    }

    // MARK: Render thread

    /// Renders `n` mono frames into `out`. `hostTime` is when the first of them plays.
    func render(frameCount n: Int, hostTime: UInt64, into out: UnsafeMutablePointer<Float>) {
        takePending()
        out.update(repeating: 0, count: n)
        let startPulse = pulse(at: frame)
        let startBar = barStart
        if active != nil, pulsesPerFrame > 0 { schedule(until: frame + Int64(n)) }
        mix(n, into: out)
        let length = active?.length ?? 1
        let running = active != nil
        let pps = pulsesPerFrame * sampleRate
        _ = playhead.withLockIfAvailable {
            $0 = Playhead(hostTime: hostTime, pulse: startPulse, barStart: startBar, barLength: length,
                          pulsesPerSecond: pps, running: running)
        }
        frame += Int64(n)
    }

    private func takePending() {
        guard let p = pending.withLockIfAvailable({ (p: inout Pending) -> Pending in
            let taken = p
            p = Pending()
            return taken
        }) else { return }
        if p.reset {
            frame = 0
            baseFrame = 0
            basePulse = 0
            barStart = 0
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
        let now = pulse(at: frame) - barStart - pulsesPerFrame / 2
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
            let target = barStart + (isHit ? cycle.events[nextIndex].offset : cycle.length)
            let f = frame(of: target)
            if f >= end { break }
            if isHit {
                let e = cycle.events[nextIndex]
                let at = max(f, frame)
                start(e, delay: Int(at - frame))
                onHit?(at, e)
                nextIndex += 1
            } else {
                barStart += cycle.length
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
        let voice = Voice(sound: e.sound, position: 0, gain: e.gain, delay: delay)
        if voiceCount < Self.maxVoices {
            voices[voiceCount] = voice
            voiceCount += 1
        } else {
            voices[0] = voice  // Full: drop one rather than allocate.
        }
    }

    private func mix(_ n: Int, into out: UnsafeMutablePointer<Float>) {
        var i = 0
        while i < voiceCount {
            var v = voices[i]
            let samples = sounds[Int(v.sound)]
            var o = v.delay
            var p = v.position
            while o < n && p < samples.count {
                out[o] += samples[p] * v.gain
                o += 1
                p += 1
            }
            if p >= samples.count {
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
