import Foundation
import MediaPlayer
import Observation

/// The app's state, which drives the engine. Every change goes through a method here so the
/// engine always plays what the screen shows.
@MainActor
@Observable
final class AppModel {
    enum Mode: String, Codable, CaseIterable, Identifiable {
        case click, groove
        var id: String { rawValue }
        var title: String { self == .click ? "Click" : "Groove" }
    }

    static let tempoRange = 20...300

    private(set) var mode = Mode.click
    private(set) var bpm = 100
    private(set) var click = BasicClick()
    private(set) var groove = Groove()
    private(set) var gap = Gap()
    private(set) var isPlaying = false
    /// Pads hit while playing are written into the groove, on the nearest step.
    private(set) var isRecording = false
    private(set) var errorMessage: String?

    /// The user's own samples, in Documents/Samples.
    let samples = UserSamples()
    /// Saved presets, and the setup in use (saved as it changes).
    let library: Library
    /// The preset the setup in use was loaded from or saved as.
    private(set) var presetID: UUID?

    @ObservationIgnored private let engine: any AudioPlaying
    @ObservationIgnored private let kits = KitSwitch(.tight)
    @ObservationIgnored private var previewTask: Task<Void, Never>?
    @ObservationIgnored private var taps = TapTempo()
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    /// Tests pass their own library and audio.
    init(library: Library? = nil, engine: (any AudioPlaying)? = nil) {
        let library = library ?? Library()
        let engine = engine ?? ClickEngine()
        self.library = library
        self.engine = engine
        if let current = library.loadCurrent() {
            let s = current.setup
            mode = s.mode
            bpm = s.bpm
            click = s.click
            groove = s.groove
            gap = s.gap
            presetID = current.presetID
            engine.setGap(gap)
        }
        followKit()
        engine.setTempo(Double(bpm))
        engine.setPattern(activePattern)
        engine.onStopped = { [weak self] in
            self?.isPlaying = false
            self?.updateNowPlaying()
        }
        setUpRemoteCommands()
        #if DEBUG
        // For screenshots: `-mode groove` opens on the groove pad.
        if let mode = UserDefaults.standard.string(forKey: "mode").flatMap(Mode.init) { setMode(mode) }
        #endif
    }

    /// The meter of whichever mode is showing.
    var meter: Meter { mode == .click ? click.meter : groove.meter }

    private var activePattern: Pattern { mode == .click ? click.pattern() : groove.pattern(in: kits.sounding) }

    /// Sets the groove's kit. It's saved at once; the engine moves to it when it's loaded.
    func setKit(_ kit: DrumKit) { updateGroove { $0.kit = kit } }

    /// A tap on a kit: the groove's from now on, and heard once it's loaded if stopped.
    func chooseKit(_ kit: DrumKit) {
        previewTask?.cancel()
        setKit(kit)
        guard !isPlaying else { return }
        previewTask = Task { [weak self] in
            await self?.kits.settle()
            guard let hits = self?.groove.kitPreview(in: kit) else { return }
            for (i, hit) in hits.enumerated() {
                if i > 0 { try? await Task.sleep(for: .seconds(0.2)) }
                // Another kit tap or Play cancels it; a preset may have changed the kit.
                guard !Task.isCancelled, let self, !self.isPlaying, self.kits.sounding == kit else { return }
                self.preview(hit.sound, volume: hit.volume)
            }
        }
    }

    /// Has the engine play the groove's kit, loading it first so nothing stalls.
    private func followKit() {
        let kit = groove.kit
        // With no drum on a pad, the preview's aren't among the groove's.
        // Each once: two pads can share a drum, and the preview's are mostly the pads'.
        let sounds = Set(groove.sounds(in: kit) + groove.kitPreview(in: kit).map(\.sound))
        let missing = engine.unloaded(Array(sounds))
        kits.follow(kit, sounds: sounds, load: missing.isEmpty ? nil : { [engine] in await engine.load(missing) }) { [weak self] in
            guard let self, self.mode == .groove else { return }
            self.engine.setPattern(self.activePattern)
        }
    }

    func setMode(_ new: Mode) {
        guard new != mode else { return }
        previewTask?.cancel()
        mode = new
        if new == .click { isRecording = false }
        engine.setPattern(activePattern)
        changed()
    }

    func setTempo(_ value: Int) {
        let clamped = min(max(value, Self.tempoRange.lowerBound), Self.tempoRange.upperBound)
        guard clamped != bpm else { return }
        bpm = clamped
        engine.setTempo(Double(clamped))
        changed()
    }

    func nudgeTempo(by delta: Int) { setTempo(bpm + delta) }

    func tap() {
        if let tapped = taps.tap(at: ProcessInfo.processInfo.systemUptime, range: Self.tempoRange) { setTempo(tapped) }
    }

    func update(_ change: (inout BasicClick) -> Void) {
        var new = click
        change(&new)
        guard new != click else { return }
        click = new
        if mode == .click { engine.setPattern(new.pattern()) }
        changed()
    }

    func updateGroove(_ change: (inout Groove) -> Void) {
        var new = groove
        change(&new)
        guard new != groove else { return }
        groove = new
        followKit()
        if mode == .groove { engine.setPattern(activePattern) }
        changed()
    }

    /// Sets the meter of whichever mode is showing.
    func setMeter(_ new: Meter) {
        if mode == .click { update { $0.setMeter(new) } } else { updateGroove { $0.setMeter(new) } }
    }

    func setGap(_ new: Gap) {
        guard new != gap else { return }
        gap = new
        engine.setGap(new)
        changed()
    }

    // MARK: Presets

    /// Everything a preset saves, as it is now.
    var setup: Setup { Setup(mode: mode, bpm: bpm, click: click, groove: groove, gap: gap) }

    var currentPreset: Preset? { library.preset(presetID) }

    /// Whether the setup differs from the preset it came from.
    var isEdited: Bool { currentPreset.map { $0.setup != setup } ?? false }

    /// Switches to a preset. If the click is playing it carries on, in the new pattern from the
    /// next bar.
    func load(_ preset: Preset) {
        apply(preset.setup)
        presetID = preset.id
        changed()
    }

    func saveAsNew(named name: String) {
        presetID = library.add(name, setup: setup).id
        changed()
    }

    /// Saves the setup over the preset it came from.
    func saveChanges() {
        guard let id = presetID else { return }
        library.update(id, setup: setup)
        changed()
    }

    /// A preset made by an import, saved under a free name and switched to.
    func addImported(named name: String, setup: Setup) {
        load(library.add(library.freeName(name), setup: setup))
    }

    func deletePreset(_ id: UUID) {
        library.delete(id)
        if id == presetID { presetID = nil }
        changed()
    }

    /// Saves the setup in use now rather than after the usual pause (the app is going to the
    /// background).
    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        library.saveCurrent(.init(setup: setup, presetID: presetID))
    }

    private func apply(_ s: Setup) {
        previewTask?.cancel()
        if s.mode != mode, s.mode == .click { isRecording = false }
        mode = s.mode
        click = s.click
        groove = s.groove
        followKit()
        engine.setPattern(activePattern)
        if s.bpm != bpm {
            bpm = s.bpm
            engine.setTempo(Double(bpm))
        }
        gap = s.gap
        engine.setGap(gap)
    }

    /// After any change: the lock screen's info, and saving the setup a moment later (so a
    /// drag doesn't write a file per step).
    private func changed() {
        updateNowPlaying()
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func toggleRecording() { isRecording.toggle() }

    /// A pad hit: it sounds now, and when recording while playing it's written on the nearest
    /// step. A step still ahead is left to the pattern to play on the grid; one already passed,
    /// or too close to be scheduled any more, sounds now as well.
    func hitPad(_ pad: Int, velocity: Groove.Velocity) {
        let p = groove.pads[pad]
        if isRecording, isPlaying, mode == .groove, let at = engine.currentPosition() {
            let bars = groove.bars
            let pulse = Double(((at.bar % bars) + bars) % bars) * Double(groove.meter.beats) + at.pulse
            let (step, ahead) = groove.nearestStep(to: pulse)
            let current = groove.hit(pad: pad, step: step)
            if (current?.rawValue ?? 0) < velocity.rawValue { updateGroove { $0.set(pad: pad, step: step, velocity) } }
            let secondsAhead = ahead * 60 / Double(bpm)
            if secondsAhead > engine.renderLead { return }
        }
        do {
            let sound = kits.sounding.sound(for: p.sound)
            try engine.trigger(sound, velocity: velocity, gain: Float(p.volume), choke: sound.chokeGroup)
        } catch {
            errorMessage = "The pad couldn't play: \(error.localizedDescription)"
        }
    }

    /// Plays a sound once, as when choosing one: in Groove, a drum from the groove's kit.
    func preview(_ sound: SoundID, volume: Double = 1) {
        do {
            try engine.trigger(mode == .groove ? kits.sounding.sound(for: sound) : sound, velocity: .hard, gain: Float(volume))
        } catch {
            errorMessage = "The sound couldn't play: \(error.localizedDescription)"
        }
    }

    func togglePlaying() { isPlaying ? stop() : play() }

    func play() {
        previewTask?.cancel()
        do {
            try engine.start()
            isPlaying = true
            errorMessage = nil
        } catch {
            errorMessage = "The click couldn't start: \(error.localizedDescription)"
        }
        updateNowPlaying()
    }

    func stop() {
        engine.stop()
        isPlaying = false
        updateNowPlaying()
    }

    func dismissError() { errorMessage = nil }

    /// See `ClickEngine.currentPosition()`.
    func currentPosition() -> PlayPosition? { engine.currentPosition() }

    // MARK: Lock screen

    private func setUpRemoteCommands() {
        let commands = MPRemoteCommandCenter.shared()
        commands.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.play() }
            return .success
        }
        commands.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.stop() }
            return .success
        }
        commands.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlaying() }
            return .success
        }
    }

    private func updateNowPlaying() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: "ClickPocket",
            MPMediaItemPropertyArtist: "\(bpm) BPM · \(meter) · \(mode.title)",
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
    }
}
