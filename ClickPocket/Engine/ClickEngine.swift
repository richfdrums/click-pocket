import AVFoundation

/// What's being heard: the bar (counted from Play), the pulse within it (2.5 is halfway
/// through the third pulse), and whether the gap click silences the bar.
struct PlayPosition: Equatable {
    var bar: Int
    var pulse: Double
    var silent: Bool
}

/// What the app needs of the audio, so that tests can stand in for it without making a sound.
@MainActor
protocol AudioPlaying: AnyObject {
    var onStopped: (() -> Void)? { get set }
    var renderLead: TimeInterval { get }
    func setTempo(_ bpm: Double)
    func setPattern(_ new: Pattern)
    func setGap(_ new: Gap)
    func start() throws
    func stop()
    func trigger(_ sound: SoundID, velocity: Groove.Velocity?, gain: Float, choke: Int32) throws
    func unloaded(_ sounds: [SoundID]) -> [SoundID]
    func load(_ sounds: [SoundID]) async
    func currentPosition() -> PlayPosition?
}

extension AudioPlaying {
    func trigger(_ sound: SoundID, velocity: Groove.Velocity?, gain: Float) throws {
        try trigger(sound, velocity: velocity, gain: gain, choke: 0)
    }
}

/// The audio side: the session, an AVAudioEngine with one source node, and a Sequencer
/// rendering into it. It plays alone (no mixing with other apps) and keeps going with the
/// screen locked (`UIBackgroundModes: audio`).
///
/// The audio engine runs while the click plays, and also briefly after a pad is hit with the
/// click stopped, so pads can be played on their own: it shuts down `idleTimeout` after the
/// last hit.
@MainActor
final class ClickEngine: AudioPlaying {
    /// Called when the system stops the click: a phone call, or headphones unplugged.
    var onStopped: (() -> Void)?
    /// Whether the pattern is playing.
    private(set) var isPlaying = false

    static let idleTimeout: Duration = .seconds(8)

    private var engine = AVAudioEngine()
    private var isRunning = false
    private var node: AVAudioSourceNode?
    private var sequencer: Sequencer?
    /// The sequencer's sounds.
    private var bank: SoundBank?
    private var tempo = 100.0
    private var pattern: Pattern?
    private var gap = Gap()
    private var outputLatency: TimeInterval = 0
    private var bufferDuration: TimeInterval = 0.005
    private var idleShutdown: Task<Void, Never>?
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
                    self.bufferDuration = session.ioBufferDuration
                    if unplugged { self.stopForSystem() }
                }
            },
            center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { note in
                let changed = note.object as AnyObject?
                MainActor.assumeIsolated {
                    guard changed === self.engine, self.isRunning else { return }
                    // The engine stopped itself (the output changed, maybe its sample rate).
                    self.isRunning = false
                    do {
                        try self.run()
                        if self.isPlaying { self.sequencer?.reset() }
                    } catch {
                        self.stopForSystem()
                    }
                }
            },
            center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: session, queue: .main) { _ in
                MainActor.assumeIsolated {
                    let wasPlaying = self.isPlaying
                    self.isRunning = false
                    self.isPlaying = false
                    self.engine = AVAudioEngine()
                    self.node = nil
                    self.sequencer = nil
                    self.bank = nil
                    if wasPlaying { self.onStopped?() }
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

    /// Plays the pattern from the top of the bar.
    func start() throws {
        idleShutdown?.cancel()
        try run()
        sequencer?.reset()
        isPlaying = true
    }

    func stop() {
        isPlaying = false
        sequencer?.pause()
        shutDown()
    }

    /// Sounds a pad now, starting the audio if the click is stopped.
    func trigger(_ sound: SoundID, velocity: Groove.Velocity?, gain: Float, choke: Int32 = 0) throws {
        try run()
        sequencer?.trigger(sound, velocity: velocity, gain: gain, choke: choke)
        guard !isPlaying else { return }
        idleShutdown?.cancel()
        idleShutdown = Task { [weak self] in
            try? await Task.sleep(for: Self.idleTimeout)
            guard !Task.isCancelled, let self, !self.isPlaying else { return }
            self.shutDown()
        }
    }

    /// The sounds of `sounds` that playing them would have to decode. None before the audio has
    /// first started: nothing is playing then that decoding could hold up.
    func unloaded(_ sounds: [SoundID]) -> [SoundID] {
        sounds.filter { bank?.undecoded($0) != nil }
    }

    /// Decodes `sounds` away from the main thread and puts them in the bank.
    func load(_ sounds: [SoundID]) async {
        guard let bank else { return }
        let sources = sounds.compactMap { id in bank.undecoded(id).map { (id, $0) } }
        let rate = bank.sampleRate
        let decoded = await Task.detached(priority: .userInitiated) {
            sources.map { id, source in (id, SoundBank.decode(source, sampleRate: rate)) }
        }.value
        for (id, layers) in decoded { bank.insert(id, layers) }
    }

    /// How far ahead of what's heard the render thread is: a hit due sooner than this has
    /// already been scheduled (or passed over).
    var renderLead: TimeInterval { outputLatency + 2 * bufferDuration }

    /// Nil when stopped, or before the first pulse is heard.
    func currentPosition() -> PlayPosition? {
        guard isPlaying, let sequencer else { return nil }
        let head = sequencer.playhead.withLock { $0 }
        guard head.running, head.hostTime != 0 else { return nil }
        let now = AVAudioTime.seconds(forHostTime: mach_absolute_time())
        let heard = AVAudioTime.seconds(forHostTime: head.hostTime) + outputLatency
        let pulse = head.pulse + (now - heard) * head.pulsesPerSecond
        guard pulse >= 0 else { return nil }
        let at = head.position(at: pulse)
        return PlayPosition(bar: at.bar, pulse: at.pulseInBar, silent: at.silent)
    }

    /// Starts the audio engine if it isn't running, with the pattern stopped.
    private func run() throws {
        guard !isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [])
        try? session.setPreferredIOBufferDuration(0.005)
        try session.setActive(true)
        outputLatency = session.outputLatency
        bufferDuration = session.ioBufferDuration
        let sequencer = try prepare()
        sequencer.pause()
        sequencer.setTempo(tempo)
        sequencer.setGap(gap)
        if let pattern { sequencer.setPattern(pattern) }
        try engine.start()
        isRunning = true
    }

    private func shutDown() {
        idleShutdown?.cancel()
        idleShutdown = nil
        guard isRunning else { return }
        engine.stop()
        isRunning = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// The sequencer for the output's current sample rate, rebuilt when the rate changes.
    private func prepare() throws -> Sequencer {
        var rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        if rate <= 0 { rate = 48_000 }
        if let sequencer, sequencer.sampleRate == rate { return sequencer }
        if let node { engine.detach(node) }
        let bank = SoundBank(sampleRate: rate)
        let sequencer = Sequencer(sampleRate: rate, bank: bank)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) else {
            throw NSError(domain: "ClickPocket", code: 1, userInfo: [NSLocalizedDescriptionKey: "No audio format at \(rate) Hz"])
        }
        let node = AVAudioSourceNode(format: format, renderBlock: Self.renderBlock(sequencer))
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        self.node = node
        self.sequencer = sequencer
        self.bank = bank
        return sequencer
    }

    private func stopForSystem() {
        let wasPlaying = isPlaying
        isPlaying = false
        sequencer?.pause()
        shutDown()
        if wasPlaying { onStopped?() }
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
