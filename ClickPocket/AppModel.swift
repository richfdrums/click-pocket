import Foundation
import MediaPlayer
import Observation

/// The app's state, which drives the engine. Every change goes through a method here so the
/// engine always plays what the screen shows.
@MainActor
@Observable
final class AppModel {
    static let tempoRange = 20...300

    private(set) var bpm = 100
    private(set) var click = BasicClick()
    private(set) var gap = Gap()
    private(set) var isPlaying = false
    private(set) var errorMessage: String?

    @ObservationIgnored private let engine = ClickEngine()
    @ObservationIgnored private var taps = TapTempo()

    init() {
        engine.setTempo(Double(bpm))
        engine.setPattern(click.pattern())
        engine.onStopped = { [weak self] in
            self?.isPlaying = false
            self?.updateNowPlaying()
        }
        setUpRemoteCommands()
    }

    func setTempo(_ value: Int) {
        let clamped = min(max(value, Self.tempoRange.lowerBound), Self.tempoRange.upperBound)
        guard clamped != bpm else { return }
        bpm = clamped
        engine.setTempo(Double(clamped))
        updateNowPlaying()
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
        engine.setPattern(new.pattern())
        updateNowPlaying()
    }

    func setGap(_ new: Gap) {
        guard new != gap else { return }
        gap = new
        engine.setGap(new)
    }

    func togglePlaying() { isPlaying ? stop() : play() }

    func play() {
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
    func currentPosition() -> (pulse: Double, silent: Bool)? { engine.currentPosition() }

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
            MPMediaItemPropertyArtist: "\(bpm) BPM · \(click.meter)",
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
    }
}
