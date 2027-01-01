import Foundation
import Testing
@testable import ClickPocket

/// Stands in for the audio: the pattern it holds and what it's been asked to play.
@MainActor
private final class RecordingAudio: AudioPlaying {
    var onStopped: (() -> Void)?
    var renderLead: TimeInterval { 0 }
    var pattern: Pattern?
    var starts = 0
    var triggered: [SoundID] = []
    var choked: [Int32] = []
    var loaded: [SoundID] = []

    func setTempo(_ bpm: Double) {}
    func setPattern(_ new: Pattern) { pattern = new }
    func setGap(_ new: Gap) {}
    func start() throws { starts += 1 }
    func stop() {}
    func trigger(_ sound: SoundID, velocity: Groove.Velocity?, gain: Float, choke: Int32) throws {
        triggered.append(sound)
        choked.append(choke)
    }
    func unloaded(_ sounds: [SoundID]) -> [SoundID] { [] }
    func load(_ sounds: [SoundID]) async { loaded += sounds }
    func currentPosition() -> PlayPosition? { nil }
}

/// Makes a voice's words when the test says so, so it can look at the stage while they aren't ready.
@MainActor
private final class Workshop {
    private var waiting: [String: CheckedContinuation<CountWordSet?, Never>] = [:]
    var asked: [String] = []

    func make(_ voice: CountVoice) async -> CountWordSet? {
        asked.append(voice.id)
        return await withCheckedContinuation { waiting[voice.id] = $0 }
    }

    func finish(_ id: String, with set: CountWordSet?) { waiting.removeValue(forKey: id)?.resume(returning: set) }
    func isWaiting(for id: String) -> Bool { waiting[id] != nil }
}

/// Words of a made-up voice: each a short tone, "heard" `heard` seconds in.
private func words(_ voice: String, heard: Double = 0.1) -> CountWordSet {
    CountWordSet(voice: voice, words: (1...8).map { n in
        .init(sound: CountWords.id(voice: voice, word: n), samples: [Float](repeating: 0.1, count: 2400), heardAt: heard)
    })
}

@MainActor
final class CountVoiceTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "CountVoiceTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    private let audio = RecordingAudio()
    private let workshop = Workshop()
    private let suite = "CountVoiceTests-\(UUID().uuidString)"
    private var defaults: UserDefaults { UserDefaults(suiteName: suite)! }

    deinit {
        try? FileManager.default.removeItem(at: folder)
        UserDefaults().removePersistentDomain(forName: suite)
    }

    // The app's default click voices, as a stage plays them.
    private let accent = BasicClick().accent
    private let beat = BasicClick().beat

    private func voices(installed: Set<String> = ["tylean", "samantha"]) -> CountVoices {
        CountVoices(isAvailable: { installed.contains($0.id) }, make: { [workshop] in await workshop.make($0) })
    }

    private func app(installed: Set<String> = ["tylean", "samantha"]) -> AppModel {
        AppModel(library: Library(folder: folder), setlists: SetlistStore(folder: folder), engine: audio,
                 voices: voices(installed: installed), defaults: defaults)
    }

    /// A setlist with a 3-beat song at 140 BPM, then one of 5, opened on the stage.
    private func stage(_ model: AppModel) throws {
        let list = try #require(model.setlists.add("Friday"))
        model.setlists.addSong(to: list.id, name: "Waltz for Debby", bpm: 140, beats: 3)
        model.setlists.addSong(to: list.id, name: "Take Five", bpm: 172, beats: 5)
        model.openStage(try #require(model.setlists.setlist(list.id)))
    }

    private var clickSounds: [SoundID] { [accent.sound, beat.sound, beat.sound] }
    private func spoken(_ voice: String, _ n: Int) -> [SoundID] { (1...n).map { CountWords.id(voice: voice, word: $0) } }

    /// Lets the tasks the model started run until `done`.
    private func settle(_ done: () -> Bool) async {
        for _ in 0..<600 where !done() { try? await Task.sleep(for: .milliseconds(5)) }
    }

    // MARK: The pattern

    @Test(arguments: Song.beatRange)
    func theClickPatternIsAsItWas(_ beats: Int) {
        let pattern = Song(name: "S", bpm: 120, beats: beats).pattern(accent: accent, beat: beat)
        #expect(pattern.length == Double(beats))
        #expect(pattern.events.map(\.offset) == (0..<beats).map(Double.init))
        #expect(pattern.events.first?.sound == accent.sound)
        #expect(pattern.events.dropFirst().allSatisfy { $0.sound == beat.sound })
        #expect(pattern.events.allSatisfy { $0.choke == 0 })
    }

    @Test(arguments: Song.beatRange)
    func theVoicePatternCountsEachBeat(_ beats: Int) {
        let pattern = Song(name: "S", bpm: 120, beats: beats).pattern(accent: accent, beat: beat, words: words("v"))
        #expect(pattern.length == Double(beats))
        #expect(pattern.barLength == Double(beats))
        #expect(pattern.events.map(\.sound) == spoken("v", beats))
        // No accent on "one": every word is at the beat's volume.
        #expect(pattern.events.allSatisfy { $0.gain == Float(beat.volume) })
        #expect(pattern.events.allSatisfy { $0.velocity == nil })
        // Each starts 0.1 s early (0.2 of a beat at 120 BPM), and "one", which can't, on beat 1.
        #expect(pattern.events.first?.offset == 0)
        for (i, e) in pattern.events.enumerated().dropFirst() { #expect(abs(e.offset - (Double(i) - 0.2)) < 1e-9) }
        #expect(pattern.events.map(\.offset) == pattern.events.map(\.offset).sorted())
    }

    @Test func aWordNeverStartsMoreThanHalfABeatEarly() {
        // 0.17 s at 300 BPM is 0.85 of a beat.
        let pattern = Song(name: "S", bpm: 300, beats: 4).pattern(accent: accent, beat: beat, words: words("v", heard: 0.17))
        #expect(pattern.events.map(\.offset) == [0, 0.5, 1.5, 2.5])
    }

    @Test func theWordsCutEachOtherOffInAGroupOfTheirOwn() {
        let pattern = Song(name: "S", bpm: 200, beats: 8).pattern(accent: accent, beat: beat, words: words("v"))
        #expect(Set(pattern.events.map(\.choke)) == [CountWords.chokeGroup])
        // Not none, and not the hi-hats' group.
        #expect(CountWords.chokeGroup != 0)
        #expect(CountWords.chokeGroup != SoundID.hatClosed.chokeGroup)
        #expect(CountWords.chokeGroup != SoundID.hatOpen.chokeGroup)
    }

    // MARK: The stage

    @Test func theChoiceIsTheClickAtFirst() throws {
        let model = app()
        #expect(model.countWith == .click)
        try stage(model)
        #expect(audio.pattern?.events.map(\.sound) == clickSounds)
        #expect(!workshop.isWaiting(for: "tylean"))
    }

    @Test func withWordsNotReadyTheClickPlaysUntilTheyAre() async throws {
        let model = app()
        model.setCountWith(.voice)
        try stage(model)
        await settle { self.workshop.isWaiting(for: "tylean") }
        #expect(workshop.asked == ["tylean"])
        // Not ready: the click is on the engine, and Play, Next and Previous don't wait for the words.
        #expect(audio.pattern?.events.map(\.sound) == clickSounds)
        model.play()
        model.nextSong()
        #expect(audio.pattern?.events.map(\.sound) == [accent.sound] + [SoundID](repeating: beat.sound, count: 4))
        model.previousSong()
        #expect(audio.starts == 3)
        #expect(audio.pattern?.events.map(\.sound) == clickSounds)
        #expect(model.voices.status(of: .default) == .making)

        // Ready: the words replace the click, in the song that's playing.
        workshop.finish("tylean", with: words("tylean"))
        await settle { self.audio.pattern?.events.first?.sound != self.accent.sound }
        #expect(audio.pattern?.events.map(\.sound) == spoken("tylean", 3))
        #expect(audio.loaded.count == 8)
        #expect(model.isPlaying)
        model.nextSong()
        #expect(audio.pattern?.events.map(\.sound) == spoken("tylean", 5))
    }

    @Test func wordsThatCantBeMadeLeaveTheClick() async throws {
        let model = app()
        model.setCountWith(.voice)
        try stage(model)
        await settle { self.workshop.isWaiting(for: "tylean") }
        workshop.finish("tylean", with: nil)
        await settle { model.voices.status(of: .default) == .failed }
        #expect(model.voices.status(of: .default) == .failed)
        #expect(audio.pattern?.events.map(\.sound) == clickSounds)
        // Choosing it again tries again.
        model.chooseVoice(.default)
        await settle { self.workshop.isWaiting(for: "tylean") }
        #expect(workshop.asked == ["tylean", "tylean"])
    }

    @Test func choosingClickPutsTheClickBack() async throws {
        let model = app()
        model.setCountWith(.voice)
        try stage(model)
        await settle { self.workshop.isWaiting(for: "tylean") }
        workshop.finish("tylean", with: words("tylean"))
        await settle { self.audio.pattern?.events.first?.sound != self.accent.sound }
        #expect(audio.pattern?.events.map(\.sound) == spoken("tylean", 3))
        model.setCountWith(.click)
        #expect(audio.pattern?.events.map(\.sound) == clickSounds)
    }

    @Test func choosingAVoiceStoppedSaysOneTwoThreeFour() async throws {
        let model = app()
        model.setCountWith(.voice)
        try stage(model)
        await settle { self.workshop.isWaiting(for: "tylean") }
        workshop.finish("tylean", with: words("tylean", heard: 0.01))
        await settle { self.audio.pattern?.events.first?.sound != self.accent.sound }
        model.chooseVoice(try #require(CountVoice.voice("samantha")))
        await settle { self.workshop.isWaiting(for: "samantha") }
        workshop.finish("samantha", with: words("samantha", heard: 0.01))
        // 140 BPM: four words 0.43 s apart, four whatever the song's count.
        await settle { self.audio.triggered.count == 4 }
        #expect(audio.triggered == spoken("samantha", 4))
        #expect(audio.choked.allSatisfy { $0 == CountWords.chokeGroup })
        #expect(audio.pattern?.events.map(\.sound) == spoken("samantha", 3))
    }

    @Test func choosingAVoiceWhilePlayingSwapsItWithoutAPreview() async throws {
        let model = app()
        model.setCountWith(.voice)
        try stage(model)
        await settle { self.workshop.isWaiting(for: "tylean") }
        workshop.finish("tylean", with: words("tylean"))
        await settle { self.audio.pattern?.events.first?.sound != self.accent.sound }
        model.play()
        model.chooseVoice(try #require(CountVoice.voice("samantha")))
        await settle { self.workshop.isWaiting(for: "samantha") }
        workshop.finish("samantha", with: words("samantha"))
        await settle { self.audio.pattern?.events.first?.sound == CountWords.id(voice: "samantha", word: 1) }
        #expect(audio.pattern?.events.map(\.sound) == spoken("samantha", 3))
        try? await Task.sleep(for: .milliseconds(100))
        #expect(audio.triggered.isEmpty)
    }

    // MARK: Remembering

    @Test func theChoiceIsRemembered() throws {
        let model = app()
        model.setCountWith(.voice)
        model.chooseVoice(try #require(CountVoice.voice("samantha")))
        let later = app()
        #expect(later.countWith == .voice)
        #expect(later.countVoice?.id == "samantha")
        later.setCountWith(.click)
        #expect(app().countWith == .click)
    }

    @Test func aRememberedVoiceThatIsMissingFallsBackToTheDefault() throws {
        app().chooseVoice(try #require(CountVoice.voice("samantha")))
        // A phone with no Samantha (or an update that took her away).
        let other = app(installed: ["tylean"])
        #expect(other.voices.available.map(\.id) == ["tylean"])
        #expect(other.countVoice?.id == "tylean")
        // It is remembered still, and comes back when the phone has it again.
        #expect(other.voiceID == "samantha")
        #expect(app().countVoice?.id == "samantha")
        // No voice at all: none to count with.
        #expect(app(installed: []).countVoice == nil)
    }

    @Test func aVoiceThatsNotInstalledIsNotListed() {
        #expect(voices(installed: ["tylean"]).available.map(\.id) == ["tylean"])
        #expect(voices().available.map(\.id) == ["tylean", "samantha"])
    }

    // MARK: Credits and lists

    @Test func theRecordingIsCreditedToItsAuthor() throws {
        let credits = CountVoice.shippedCredits
        let credit = try #require(credits.first)
        #expect(credits.count == 1)
        #expect(credit.lines.contains("Voice by TyLean Tuijl"))
        #expect(credit.lines.contains("Licensed CC BY 3.0"))
        #expect(credit.lines.contains { $0.hasPrefix("Changed for ClickPocket") })
        #expect(credit.source.absoluteString == "https://freesound.org/people/TyLean/sounds/390514/")
        #expect(credit.license.absoluteString == "https://creativecommons.org/licenses/by/3.0/")
        // LICENSES.md says it too.
        let licenses = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "ClickPocket/Sounds/LICENSES.md"), encoding: .utf8)
        #expect(licenses.contains("TyLean Tuijl"))
        #expect(licenses.contains(credit.source.absoluteString))
        #expect(licenses.contains(credit.license.absoluteString))
    }

    @Test func theWordsAreInNoSoundList() throws {
        let words = spoken("tylean", 8)
        for id in words {
            #expect(id.isCountWord)
            #expect(SoundCatalog.info(id) == nil)
            #expect(!SoundCatalog.builtIn.contains { $0.id == id })
            #expect(!SoundCatalog.kitSounds.contains { $0.id == id })
        }
        // samples.json doesn't know them: an unknown section there would be read as percussion.
        let url = try #require(Bundle.main.url(forResource: "samples", withExtension: "json"))
        #expect(try !String(contentsOf: url, encoding: .utf8).contains("count"))
        #expect(SoundCatalog.sounds(in: .percussion).allSatisfy { !$0.id.isCountWord })
    }

    @Test func aRecordingHasItsEightFiles() {
        #expect(CountVoice.default.files == (1...8).map { "count-tylean-\($0).caf" })
        #expect(CountVoice.default.isAvailable)
    }

    // MARK: The words

    /// A word in silence: a hiss for `hiss` seconds (nothing under 1 kHz in it), then a 200 Hz voice.
    private func word(hiss: Double, voiced: Double, gain: Float = 0.3) -> [Float] {
        let rate = CountWords.rate
        var noise = Synth.Noise()
        var highPass = Synth.HighPass(cutoff: 3000, sampleRate: rate)
        var out = [Float](repeating: 0, count: Int(0.2 * rate))
        for _ in 0..<Int(hiss * rate) { out.append(Float(highPass.process(noise.next())) * gain) }
        for i in 0..<Int(voiced * rate) {
            let t = Double(i) / rate
            out.append(gain * Float(sin(2 * .pi * 200 * t)) * Float(min(1, t / 0.01)))
        }
        return out + [Float](repeating: 0, count: Int(0.3 * rate))
    }

    @Test func silenceAroundAWordIsTrimmed() {
        let trimmed = CountWords.trim(word(hiss: 0, voiced: 0.3))
        #expect(abs(Double(trimmed.count) / CountWords.rate - 0.3) < 0.015)
    }

    @Test func aWordIsHeardWhereTheVoiceComesInNotAtTheHiss() {
        let plain = CountWords.heardAt(CountWords.trim(word(hiss: 0, voiced: 0.3)))
        let sibilant = CountWords.heardAt(CountWords.trim(word(hiss: 0.15, voiced: 0.3)))
        #expect(plain < 0.02, "\(plain)")
        #expect(abs(sibilant - 0.15) < 0.02, "\(sibilant)")
    }

    @Test func theWordsAreEquallyLoudAndNeverClip() throws {
        let raw = (0..<8).map { word(hiss: Double($0 % 3) * 0.05, voiced: 0.25 + Double($0) * 0.02, gain: 0.05 + Float($0) * 0.08) }
        let set = try #require(CountWords.prepare(voice: "v", words: raw))
        #expect(set.words.count == 8)
        let loudness = set.words.map { CountWords.loudness($0.samples) }
        #expect(loudness.max()! - loudness.min()! < 0.01)
        #expect(set.words.allSatisfy { $0.samples.allSatisfy { abs($0) <= CountWords.peakLimit + 1e-4 } })
        #expect(CountWords.prepare(voice: "v", words: Array(raw.dropLast())) == nil)
        #expect(CountWords.prepare(voice: "v", words: raw.dropLast() + [[Float](repeating: 0, count: 9000)]) == nil)
    }

    @Test func theWordsMatchTheClickInLoudnessWhenThereIsRoom() throws {
        let raw = (0..<8).map { _ in word(hiss: 0, voiced: 0.3, gain: 0.05) }
        let set = try #require(CountWords.prepare(voice: "v", words: raw))
        let click = CountWords.loudness(Synth.render(.woodblock, sampleRate: CountWords.rate))
        let peak = set.words[0].samples.map(abs).max() ?? 0
        #expect(abs(CountWords.loudness(set.words[0].samples) - click) < 0.1 || peak > 0.85)
    }

    @Test func theRecordedWordsAreReady() async throws {
        let set = try #require(await CountVoice.makeWords(.default))
        #expect(set.words.count == 8)
        let rate = CountWords.rate
        let seconds = set.words.map { Double($0.samples.count) / rate }
        let heard = set.words.map(\.heardAt)
        let loudness = set.words.map { CountWords.loudness($0.samples) }
        print("TyLean seconds:", seconds.map { ($0 * 1000).rounded() / 1000 })
        print("TyLean heard at:", heard.map { ($0 * 1000).rounded() / 1000 })
        print("TyLean loudness:", loudness.map { ($0 * 100).rounded() / 100 },
              "click:", CountWords.loudness(Synth.render(.woodblock, sampleRate: rate)),
              "peaks:", set.words.map { $0.samples.map(abs).max()! })
        #expect(seconds.allSatisfy { (0.3...0.8).contains($0) })
        // Six and seven begin with a long s, three and four with a softer sound; one and eight with the voice.
        #expect(heard[5] > 0.1 && heard[6] > 0.1)
        #expect(heard[0] < 0.04 && heard[7] < 0.04)
        #expect(heard[2] > heard[0] && heard[3] > heard[0])
        #expect(loudness.max()! - loudness.min()! < 0.01)
        #expect(set.words.allSatisfy { $0.samples.allSatisfy { abs($0) <= CountWords.peakLimit + 1e-4 } })
    }

    @Test func theBankHasTheWordsOnceTheyAreMade() async throws {
        let set = try #require(await CountVoice.makeWords(.default))
        CountWordTable.shared.store(set)
        for rate in [44_100.0, 48_000.0] {
            let bank = SoundBank(sampleRate: rate)
            let id = set.words[5].sound
            #expect(bank.undecoded(id) != nil)
            let r = bank.resolve(id, velocity: nil)
            #expect(r.slot > 0 && r.gain == 1)
            #expect(bank.isLoaded(id))
            let source = try #require(bank.undecoded(CountWords.id(voice: "tylean", word: 1)))
            let decoded = try #require(SoundBank.decode(source, sampleRate: rate).first?.first)
            #expect(abs(Double(decoded.count) / rate - Double(set.words[0].samples.count) / CountWords.rate) < 0.002)
        }
    }

    /// Renders a song's count the way the audio thread does and finds each word in the output by what it
    /// sounds like, not by where it was scheduled. Returns, for each word, how many milliseconds after its
    /// beat it is heard to start.
    private func lateness(of set: CountWordSet, bpm: Int, beats: Int = 4) -> [Double] {
        let rate = CountWords.rate
        let song = Song(name: "S", bpm: bpm, beats: beats)
        CountWordTable.shared.store(set)
        let bank = SoundBank(sampleRate: rate)
        let sequencer = Sequencer(sampleRate: rate, bank: bank)
        sequencer.reset()
        sequencer.setTempo(Double(bpm))
        sequencer.setPattern(song.pattern(accent: accent, beat: beat, words: set))
        let beatFrames = rate * 60 / Double(bpm)
        var out = [Float](repeating: 0, count: Int(beatFrames * Double(beats)) + 48_000)
        out.withUnsafeMutableBufferPointer { buffer in
            var done = 0
            while done < buffer.count {
                let n = min(512, buffer.count - done)
                sequencer.render(frameCount: n, hostTime: 1, into: buffer.baseAddress! + done)
                done += n
            }
        }
        return set.words.prefix(beats).enumerated().map { k, word in
            // 10 to 30 ms into the word: after the fade of the word it cut off has ended, and not just silence.
            let template = Array(word.samples[480..<1440])
            let norm = template.reduce(0) { $0 + Double($1 * $1) }.squareRoot()
            let expected = max(0, Double(k) - min(word.heardAt * Double(bpm) / 60, CountWords.mostLead)) * beatFrames
            var best = (score: -Double.infinity, start: 0)
            for start in max(0, Int(expected) - 2880)...(Int(expected) + 2880) {
                var dot = 0.0, energy = 1e-12
                for i in 0..<template.count {
                    let v = Double(out[start + 480 + i])
                    dot += v * Double(template[i])
                    energy += v * v
                }
                let score = dot / (norm * energy.squareRoot())
                if score > best.score { best = (score, start) }
            }
            #expect(best.score > 0.9, "word \(k + 1) at \(bpm): \(best.score)")
            return (Double(best.start) + word.heardAt * rate - Double(k) * beatFrames) / rate * 1000
        }
    }

    /// Each word's moment of being heard falls on its beat, to a millisecond: "one" a few ms late, for it
    /// can't start before Play, and a word whose lead is cut to half a beat at a fast tempo a little late too.
    @Test(arguments: [100, 180])
    func eachRecordedWordIsHeardOnItsBeat(_ bpm: Int) async throws {
        let set = try #require(await CountVoice.makeWords(.default))
        let late = lateness(of: set, bpm: bpm, beats: 8)
        print("TyLean at \(bpm) BPM, ms after the beat:", late.map { ($0 * 10).rounded() / 10 })
        for (k, ms) in late.enumerated() {
            let heard = set.words[k].heardAt
            let lead = k == 0 ? 0 : min(heard * Double(bpm) / 60, CountWords.mostLead) * 60 / Double(bpm)
            #expect(abs(ms - (heard - lead) * 1000) < 1, "word \(k + 1): \(ms) ms")
            #expect(ms < 25, "word \(k + 1): \(ms) ms")
        }
    }

    @Test(.enabled(if: SpeechWords.voice(named: "Samantha", language: "en-US") != nil), arguments: [100, 180])
    func eachSpokenWordIsHeardOnItsBeat(_ bpm: Int) async throws {
        let voice = try #require(CountVoice.voice("samantha"))
        let set = try #require(await CountVoice.makeWords(voice))
        let late = lateness(of: set, bpm: bpm, beats: 8)
        print("Samantha at \(bpm) BPM, ms after the beat:", late.map { ($0 * 10).rounded() / 10 })
        for (k, ms) in late.enumerated() {
            let heard = set.words[k].heardAt
            let lead = k == 0 ? 0 : min(heard * Double(bpm) / 60, CountWords.mostLead) * 60 / Double(bpm)
            #expect(abs(ms - (heard - lead) * 1000) < 1, "word \(k + 1): \(ms) ms")
        }
    }

    /// Where the phone has Samantha, her words are really made: the synthesizer's write works here.
    @Test(.enabled(if: SpeechWords.voice(named: "Samantha", language: "en-US") != nil))
    func samanthasWordsAreMadeOnThePhone() async throws {
        let voice = try #require(CountVoice.voice("samantha"))
        let started = ContinuousClock.now
        let set = try #require(await CountVoice.makeWords(voice))
        print("Samantha made in", started.duration(to: .now), "heard at:", set.words.map { ($0.heardAt * 1000).rounded() / 1000 },
              "seconds:", set.words.map { (Double($0.samples.count) / CountWords.rate * 1000).rounded() / 1000 })
        #expect(set.words.count == 8)
        #expect(set.words.allSatisfy { $0.samples.count > 2400 })
        let loudness = set.words.map { CountWords.loudness($0.samples) }
        #expect(loudness.max()! - loudness.min()! < 0.01)
    }
}
