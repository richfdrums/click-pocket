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
    /// Saved setlists.
    let setlists: SetlistStore

    /// The stage: a setlist's songs, stepped through with the click playing the current one. While it's
    /// open the engine plays the song's tempo and count, and the setup above is left alone: it isn't
    /// read from the engine, saved or changed, and is put back on the engine when the stage closes.
    struct Stage: Equatable {
        var name: String
        var songs: [Song]
        var index = 0

        var song: Song { songs[index] }
        var hasPrevious: Bool { index > 0 }
        var hasNext: Bool { index + 1 < songs.count }
    }
    private(set) var stage: Stage?

    /// What the stage counts with: the click, or a voice saying "one, two, three ...". One choice for the
    /// whole app, remembered on this device; the click at first.
    enum CountWith: String, CaseIterable {
        case click, voice
    }
    private(set) var countWith = CountWith.click
    /// The voice chosen, as remembered. It may not be on this phone (`countVoice` says which is used).
    private(set) var voiceID: String?

    @ObservationIgnored private let engine: any AudioPlaying
    @ObservationIgnored private let kits = KitSwitch(.tight)
    @ObservationIgnored private var previewTask: Task<Void, Never>?
    @ObservationIgnored private var taps = TapTempo()
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var madeVoices: CountVoices?
    @ObservationIgnored private var wordsTask: Task<Void, Never>?

    static let countWithKey = "stage.countWith"
    static let voiceKey = "stage.voice"

    /// Tests pass their own library and audio.
    init(library: Library? = nil, setlists: SetlistStore? = nil, engine: (any AudioPlaying)? = nil,
         voices: CountVoices? = nil, defaults: UserDefaults = .standard) {
        let library = library ?? Library()
        let engine = engine ?? ClickEngine()
        self.library = library
        self.setlists = setlists ?? SetlistStore()
        self.engine = engine
        self.defaults = defaults
        madeVoices = voices
        countWith = defaults.string(forKey: Self.countWithKey).flatMap(CountWith.init) ?? .click
        voiceID = defaults.string(forKey: Self.voiceKey)
        CountVoice.warmUp()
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
            guard let self, self.mode == .groove, self.stage == nil else { return }
            self.engine.setPattern(self.activePattern)
        }
    }

    func setMode(_ new: Mode) {
        guard new != mode else { return }
        previewTask?.cancel()
        mode = new
        if new == .click { isRecording = false }
        if stage == nil { engine.setPattern(activePattern) }
        changed()
    }

    func setTempo(_ value: Int) {
        let clamped = min(max(value, Self.tempoRange.lowerBound), Self.tempoRange.upperBound)
        guard clamped != bpm else { return }
        bpm = clamped
        if stage == nil { engine.setTempo(Double(clamped)) }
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
        if mode == .click, stage == nil { engine.setPattern(new.pattern()) }
        changed()
    }

    func updateGroove(_ change: (inout Groove) -> Void) {
        var new = groove
        change(&new)
        guard new != groove else { return }
        groove = new
        followKit()
        if mode == .groove, stage == nil { engine.setPattern(activePattern) }
        changed()
    }

    /// Sets the meter of whichever mode is showing.
    func setMeter(_ new: Meter) {
        if mode == .click { update { $0.setMeter(new) } } else { updateGroove { $0.setMeter(new) } }
    }

    func setGap(_ new: Gap) {
        guard new != gap else { return }
        gap = new
        if stage == nil { engine.setGap(new) }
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
        if stage == nil { engine.setPattern(activePattern) }
        if s.bpm != bpm {
            bpm = s.bpm
            if stage == nil { engine.setTempo(Double(bpm)) }
        }
        gap = s.gap
        if stage == nil { engine.setGap(gap) }
    }

    /// The tempo, pattern and gap of the setup, on the engine.
    private func putMainSetupOnEngine() {
        engine.setTempo(Double(bpm))
        engine.setPattern(activePattern)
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

    // MARK: Stage

    /// Opens the stage on a setlist's first song, stopped. Whatever was playing stops. Nothing happens
    /// for a setlist with no songs.
    func openStage(_ setlist: Setlist) {
        guard stage == nil, !setlist.songs.isEmpty else { return }
        previewTask?.cancel()
        if isPlaying { stop() }
        stage = Stage(name: setlist.name, songs: setlist.songs)
        putSongOnEngine()
        prepareWords()
        updateNowPlaying()
    }

    /// Stops the click and puts the setup back on the engine. The setup itself was never changed.
    func closeStage() {
        guard stage != nil else { return }
        previewTask?.cancel()
        wordsTask?.cancel()
        if isPlaying { stop() }
        stage = nil
        putMainSetupOnEngine()
        updateNowPlaying()
    }

    /// Goes to song `index` (0-based). Playing, it starts on beat 1 at its tempo at once; stopped, it
    /// stays stopped. Out of range does nothing.
    func goToSong(_ index: Int) {
        guard var current = stage, current.songs.indices.contains(index) else { return }
        previewTask?.cancel()
        current.index = index
        stage = current
        putSongOnEngine()
        if isPlaying {
            // From the top of its bar: the same start as Play, with the engine already holding the
            // song's tempo and pattern.
            do { try engine.start() } catch {
                engine.stop()
                isPlaying = false
                errorMessage = "The click couldn't start: \(error.localizedDescription)"
            }
        }
        updateNowPlaying()
    }

    func nextSong() { if let s = stage, s.hasNext { goToSong(s.index + 1) } }
    func previousSong() { if let s = stage, s.hasPrevious { goToSong(s.index - 1) } }

    /// The current song's tempo, and its count: the voice's words if the stage counts with a voice and its
    /// words are ready, else the beats with the accent and beat sounds. Never silent: until the words
    /// are ready the click plays, and it's swapped for them (`prepareWords`) from the next beat. No gap.
    private func putSongOnEngine() {
        guard let song = stage?.song else { return }
        engine.setGap(Gap())
        engine.setTempo(Double(song.bpm))
        engine.setPattern(song.pattern(accent: click.accent, beat: click.beat, words: readyWords))
    }

    // MARK: Count with

    /// The voice that counts: the one chosen if this phone has it, else the first it has (TyLean's).
    /// Nil if it has none.
    var countVoice: CountVoice? {
        voices.available.first { $0.id == voiceID } ?? voices.available.first
    }

    /// The voices, and their words.
    var voices: CountVoices {
        if madeVoices == nil { madeVoices = CountVoices() }
        return madeVoices!
    }

    /// The words to count with now, if the stage counts with a voice and they are made.
    private var readyWords: CountWordSet? {
        guard countWith == .voice, let voice = countVoice else { return nil }
        return voices.words(for: voice)
    }

    func setCountWith(_ new: CountWith) {
        guard new != countWith else { return }
        countWith = new
        defaults.set(new.rawValue, forKey: Self.countWithKey)
        previewTask?.cancel()
        if stage != nil { putSongOnEngine() }
        prepareWords()
    }

    /// Chooses a voice. Stopped, it says "one two three four" at the song's tempo, once its words are
    /// ready; playing, the change is heard from the next beat, with no preview.
    func chooseVoice(_ voice: CountVoice) {
        voiceID = voice.id
        defaults.set(voice.id, forKey: Self.voiceKey)
        previewTask?.cancel()
        if stage != nil { putSongOnEngine() }
        prepareWords(preview: !isPlaying)
    }

    /// Makes the words of the voice in use, away from the main thread, when the stage counts with a voice.
    /// Starting, Next and Previous don't wait for it: until the words are ready the click is on the engine,
    /// and when they are, the song's pattern is put back with them.
    private func prepareWords(preview: Bool = false) {
        guard stage != nil, countWith == .voice, let voice = countVoice else { return }
        wordsTask?.cancel()
        wordsTask = Task { [weak self] in
            guard let self, await self.voices.prepare(voice), let words = self.voices.words(for: voice) else { return }
            await self.engine.load(words.sounds)
            guard !Task.isCancelled, self.stage != nil, self.countWith == .voice, self.countVoice?.id == voice.id else { return }
            self.putSongOnEngine()
            if preview, !self.isPlaying { self.previewCount(words) }
        }
    }

    /// "One two three four" at the current song's tempo, as the count plays it: each word ahead of its beat
    /// by how long it takes to be heard. Any other play, Next or a voice change cancels it.
    private func previewCount(_ words: CountWordSet) {
        guard let song = stage?.song else { return }
        previewTask?.cancel()
        let volume = Float(click.beat.volume)
        previewTask = Task { [weak self] in
            let beat = 60 / Double(song.bpm)
            let clock = ContinuousClock()
            var start: ContinuousClock.Instant?
            for (i, word) in words.words.prefix(4).enumerated() {
                if let start {
                    // Beat 1 is where the first word was heard to start.
                    let due = start + .seconds(Double(i) * beat + words.words[0].heardAt - min(word.heardAt, beat * CountWords.mostLead))
                    if due > clock.now { try? await clock.sleep(until: due) }
                }
                guard !Task.isCancelled, let self, !self.isPlaying, self.stage != nil else { return }
                do {
                    try self.engine.trigger(word.sound, velocity: nil, gain: volume, choke: CountWords.chokeGroup)
                } catch {
                    self.errorMessage = "The voice couldn't play: \(error.localizedDescription)"
                    return
                }
                if start == nil { start = clock.now }
            }
        }
    }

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
        let (title, artist) = stage.map { ($0.song.name, "\($0.song.bpm) BPM · \($0.name)") }
            ?? ("ClickPocket", "\(bpm) BPM · \(meter) · \(mode.title)")
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: artist,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
    }
}
