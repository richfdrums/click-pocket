import AVFoundation

/// The audio side: the session, an AVAudioEngine with one source node, and a Sequencer
/// rendering into it. It plays alone (no mixing with other apps) and keeps going with the
/// screen locked (`UIBackgroundModes: audio`).
@MainActor
final class ClickEngine {
    /// Called when the system stops the click: a phone call, or headphones unplugged.
    var onStopped: (() -> Void)?
    private(set) var isRunning = false

    private var engine = AVAudioEngine()
    private var node: AVAudioSourceNode?
    private var sequencer: Sequencer?
    private var tempo = 100.0
    private var pattern: Pattern?
    private var gap = Gap()
    private var outputLatency: TimeInterval = 0
    private var observers: [NSObjectProtocol] = []

    init() {
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()
        observers = [
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: .main) { note in
                let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                guard raw.flatMap(AVAudioSession.InterruptionType.init) == .began else { return }
                MainActor.assumeIsolated { self.stopForSystem() }
            },
            center.addObserver(forName: AVAudioSession.routeChangeNotification, object: session, queue: .main) { note in
                let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                let unplugged = raw.flatMap(AVAudioSession.RouteChangeReason.init) == .oldDeviceUnavailable
                MainActor.assumeIsolated {
                    self.outputLatency = session.outputLatency
                    if unplugged { self.stopForSystem() }
                }
            },
            center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { note in
                let changed = note.object as AnyObject?
                MainActor.assumeIsolated {
                    guard changed === self.engine, self.isRunning else { return }
                    // The engine stopped itself (the output changed, maybe its sample rate).
                    do { try self.start() } catch { self.stopForSystem() }
                }
            },
            center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: session, queue: .main) { _ in
                MainActor.assumeIsolated {
                    let wasRunning = self.isRunning
                    self.isRunning = false
                    self.engine = AVAudioEngine()
                    self.node = nil
                    self.sequencer = nil
                    if wasRunning { self.onStopped?() }
                }
            },
        ]
    }

    func setTempo(_ bpm: Double) {
        tempo = bpm
        sequencer?.setTempo(bpm)
    }

    func setPattern(_ new: Pattern) {
        pattern = new
        sequencer?.setPattern(new)
    }

    func setGap(_ new: Gap) {
        gap = new
        sequencer?.setGap(new)
    }

    /// Starts from the top of the bar.
    func start() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [])
        try? session.setPreferredIOBufferDuration(0.005)
        try session.setActive(true)
        outputLatency = session.outputLatency
        let sequencer = try prepare()
        sequencer.reset()
        sequencer.setTempo(tempo)
        sequencer.setGap(gap)
        if let pattern { sequencer.setPattern(pattern) }
        try engine.start()
        isRunning = true
    }

    func stop() {
        engine.stop()
        isRunning = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// What's being heard now: the pulse counted from the start of its bar (2.5 is halfway
    /// through the third pulse) and whether the gap click silences the bar. Nil when stopped or
    /// before the first pulse is heard.
    func currentPosition() -> (pulse: Double, silent: Bool)? {
        guard isRunning, let sequencer else { return nil }
        let head = sequencer.playhead.withLock { $0 }
        guard head.running, head.hostTime != 0 else { return nil }
        let now = AVAudioTime.seconds(forHostTime: mach_absolute_time())
        let heard = AVAudioTime.seconds(forHostTime: head.hostTime) + outputLatency
        let pulse = head.pulse + (now - heard) * head.pulsesPerSecond
        guard pulse >= 0 else { return nil }
        let at = head.position(at: pulse)
        return (at.pulseInBar, at.silent)
    }

    /// The sequencer for the output's current sample rate, rebuilt when the rate changes.
    private func prepare() throws -> Sequencer {
        var rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        if rate <= 0 { rate = 48_000 }
        if let sequencer, sequencer.sampleRate == rate { return sequencer }
        if let node { engine.detach(node) }
        let sequencer = Sequencer(sampleRate: rate, bank: SoundBank(sampleRate: rate))
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) else {
            throw NSError(domain: "ClickPocket", code: 1, userInfo: [NSLocalizedDescriptionKey: "No audio format at \(rate) Hz"])
        }
        let node = AVAudioSourceNode(format: format, renderBlock: Self.renderBlock(sequencer))
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        self.node = node
        self.sequencer = sequencer
        return sequencer
    }

    private func stopForSystem() {
        guard isRunning else { return }
        stop()
        onStopped?()
    }

    /// Made outside the main actor: it runs on the audio thread.
    nonisolated private static func renderBlock(_ sequencer: Sequencer) -> AVAudioSourceNodeRenderBlock {
        { _, timestamp, frameCount, bufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            let n = Int(frameCount)
            guard buffers.count > 0, let left = buffers[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            sequencer.render(frameCount: n, hostTime: timestamp.pointee.mHostTime, into: left)
            for b in 1..<buffers.count {
                if let data = buffers[b].mData { memcpy(data, left, n * MemoryLayout<Float>.size) }
            }
            return noErr
        }
    }
}
