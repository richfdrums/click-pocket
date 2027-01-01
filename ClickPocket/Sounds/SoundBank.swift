import AVFoundation

/// Sounds decoded at the output's sample rate, in memory the render thread can read without
/// touching Swift arrays. A sound is loaded the first time a pattern or a pad needs it, on the
/// main thread, into slots of a table made up front; the render thread only reads slots it was
/// handed through the sequencer's lock, so it never sees one being filled. Loaded sounds stay
/// until the bank goes (when the sample rate changes).
///
/// Each velocity layer of a sound takes a slot per take, side by side; the render thread plays
/// the takes in turn (`turns`), so a repeated hit isn't the same sample every time.
final class SoundBank: @unchecked Sendable {
    /// Slots, each one take. The built-in sounds use about 300.
    static let capacity = 4096
    /// Longer samples are cut off here.
    static let longestSample = 12.0

    let sampleRate: Double
    /// Slot 0 is silence, for a sound that can't be loaded.
    let table: UnsafeMutablePointer<UnsafeBufferPointer<Float>>
    /// Render thread only: how many times each sound's first slot has been played.
    let turns: UnsafeMutablePointer<Int32>

    /// A hit, ready for the render thread: its first slot, how many takes follow it, and a gain
    /// to apply on top of the voice's.
    struct Resolved: Equatable {
        var slot: Int32
        var takes: Int32
        var gain: Float
    }

    private struct Layer {
        var slot: Int32
        var takes: Int32
    }

    // Main thread.
    private var used = 1
    private var loaded: [SoundID: [Layer]] = [:]
    private let source: (SoundID) -> SoundInfo.Source?

    init(sampleRate: Double, source: @escaping (SoundID) -> SoundInfo.Source? = SoundBank.catalogSource) {
        self.sampleRate = sampleRate
        self.source = source
        table = .allocate(capacity: Self.capacity)
        table.initialize(repeating: UnsafeBufferPointer(start: nil, count: 0), count: Self.capacity)
        turns = .allocate(capacity: Self.capacity)
        turns.initialize(repeating: 0, count: Self.capacity)
    }

    deinit {
        for i in 1..<used { UnsafeMutableBufferPointer(mutating: table[i]).deallocate() }
        table.deallocate()
        turns.deallocate()
    }

    /// Where a sound comes from: the catalog, or else a count voice's words, which no list offers.
    static func catalogSource(_ id: SoundID) -> SoundInfo.Source? {
        SoundCatalog.info(id)?.source ?? CountWordTable.shared.source(id)
    }

    /// The slot and gain for `sound` at `velocity`, loading the sound if it isn't yet. With no
    /// velocity (a click voice) it's the hardest layer. A sound with three layers (or more) has
    /// its dynamics in the recordings, so it plays them as they are; one with two uses the hard
    /// layer, quieter, for medium; one with one layer goes by gain alone.
    func resolve(_ sound: SoundID, velocity: Groove.Velocity?) -> Resolved {
        let layers = load(sound)
        guard !layers.isEmpty else { return Resolved(slot: 0, takes: 1, gain: 0) }
        let (index, gain): (Int, Float)
        switch (layers.count, velocity) {
        case (_, nil): (index, gain) = (layers.count - 1, 1)
        case (1, let v?): (index, gain) = (0, v.gain)
        case (2, .soft?): (index, gain) = (0, 1)
        case (2, .medium?): (index, gain) = (1, 0.7)
        case (2, .hard?): (index, gain) = (1, 1)
        case (let n, let v?): (index, gain) = ((v.rawValue - 1) * (n - 1) / 2, 1)
        }
        let layer = layers[index]
        return Resolved(slot: layer.slot, takes: layer.takes, gain: gain)
    }

    /// What `sound` has to be decoded from, or nil if it's in the bank already (or there's no
    /// such sound). With `decode` and `insert` this loads a sound without holding up the main
    /// thread, which `resolve` would.
    func undecoded(_ sound: SoundID) -> SoundInfo.Source? {
        loaded[sound] == nil ? source(sound) : nil
    }

    /// Whether `sound` loaded (it's in the bank and not silent).
    func isLoaded(_ sound: SoundID) -> Bool { !(loaded[sound]?.isEmpty ?? true) }

    private func load(_ sound: SoundID) -> [Layer] {
        if let layers = loaded[sound] { return layers }
        insert(sound, source(sound).map { Self.decode($0, sampleRate: sampleRate) } ?? [])
        return loaded[sound] ?? []
    }

    /// Every layer's takes. Empty if a layer couldn't be read. Safe on any thread.
    static func decode(_ source: SoundInfo.Source, sampleRate: Double) -> [[[Float]]] {
        switch source {
        case .synth(let kind):
            return [[Synth.render(kind, sampleRate: sampleRate)]]
        case .synth808(let piece):
            return [[Synth808.render(piece, sampleRate: sampleRate)]]
        case .clap808:
            return [[Synth808.renderClap(sampleRate: sampleRate)]]
        case .files(let layers):
            let decoded = layers.map { takes in takes.compactMap { decode($0, sampleRate: sampleRate) } }
            return decoded.contains(where: \.isEmpty) ? [] : decoded
        case .samples(let samples, let rate):
            guard let converted = resample(samples, from: rate, to: sampleRate) else { return [] }
            return [[converted]]
        }
    }

    /// Mono samples at another rate. Safe on any thread.
    static func resample(_ samples: [Float], from: Double, to: Double) -> [Float]? {
        guard !samples.isEmpty else { return nil }
        if from == to { return samples }
        guard let inFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: from, channels: 1, interleaved: false),
              let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: to, channels: 1, interleaved: false),
              let input = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: AVAudioFrameCount(samples.count)),
              let converter = AVAudioConverter(from: inFormat, to: outFormat),
              let output = AVAudioPCMBuffer(pcmFormat: outFormat,
                                            frameCapacity: AVAudioFrameCount(Double(samples.count) * to / from) + 4096)
        else { return nil }
        input.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { input.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        var fed = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, inputStatus in
            if fed {
                inputStatus.pointee = .endOfStream
                return nil
            }
            fed = true
            inputStatus.pointee = .haveData
            return input
        }
        guard status != .error, let data = output.floatChannelData, output.frameLength > 0 else { return nil }
        return Array(UnsafeBufferPointer(start: data[0], count: Int(output.frameLength)))
    }

    /// Puts a decoded sound in the bank, unless it's there already.
    func insert(_ sound: SoundID, _ decoded: [[[Float]]]) {
        guard loaded[sound] == nil else { return }
        var layers: [Layer] = []
        let needed = decoded.reduce(0) { $0 + $1.count }
        if needed > 0, used + needed <= Self.capacity {
            for takes in decoded {
                layers.append(Layer(slot: Int32(used), takes: Int32(takes.count)))
                for samples in takes {
                    let buffer = UnsafeMutableBufferPointer<Float>.allocate(capacity: samples.count)
                    _ = buffer.initialize(from: samples)
                    table[used] = UnsafeBufferPointer(buffer)
                    used += 1
                }
            }
        }
        loaded[sound] = layers
    }

    /// A file as mono samples at `sampleRate` (channels mixed down), at most `longestSample`
    /// long. Nil if it can't be read as audio.
    static func decode(_ url: URL, sampleRate: Double) -> [Float]? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let inFormat = file.processingFormat
        let frames = min(file.length, AVAudioFramePosition(longestSample * inFormat.sampleRate))
        guard frames > 0, inFormat.channelCount > 0,
              let input = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: AVAudioFrameCount(frames)),
              (try? file.read(into: input, frameCount: AVAudioFrameCount(frames))) != nil,
              let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false)
        else { return nil }
        let output: AVAudioPCMBuffer
        if inFormat.sampleRate == sampleRate && inFormat.channelCount == 1 && inFormat.commonFormat == .pcmFormatFloat32 {
            output = input
        } else {
            guard let converter = AVAudioConverter(from: inFormat, to: outFormat) else { return nil }
            converter.downmix = true
            let capacity = AVAudioFrameCount(Double(input.frameLength) * sampleRate / inFormat.sampleRate) + 4096
            guard let converted = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: capacity) else { return nil }
            var fed = false
            var error: NSError?
            let status = converter.convert(to: converted, error: &error) { _, inputStatus in
                if fed {
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                fed = true
                inputStatus.pointee = .haveData
                return input
            }
            guard status != .error else { return nil }
            output = converted
        }
        guard let data = output.floatChannelData, output.frameLength > 0 else { return nil }
        return Array(UnsafeBufferPointer(start: data[0], count: Int(output.frameLength)))
    }
}
