import SwiftUI
import UIKit

/// What the full-screen count shows at a moment: the beat's number, how bright it is (1 on the
/// beat, fading to 0 by the next), and whether it's the downbeat.
struct CountFrame: Equatable {
    var label: String
    var intensity: Double
    var downbeat: Bool

    /// `position` is `ClickEngine.currentPosition()`: nil when stopped, and nothing shows in a
    /// gap click's silent bars. Every pulse is counted, so 7/8 counts 1 to 7.
    static func at(_ position: PlayPosition?) -> CountFrame? {
        guard let position, !position.silent, position.pulse >= 0 else { return nil }
        let pulse = position.pulse
        let beat = Int(pulse)
        let p = pulse - Double(beat)
        return CountFrame(label: "\(beat + 1)", intensity: (1 - p) * (1 - p), downbeat: beat == 0)
    }
}

/// The count, full screen, in Stem Studio's click visualizer style (its ClickView): the beat
/// as a huge numeral on black, the theme's accent on the downbeat, bright on each beat and fading until the
/// next, and dark through a gap click's silent bars. Tap anywhere to play or stop; × or a swipe down closes it. The screen stays awake.
struct FullScreenClickView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss


    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: !model.isPlaying)) { _ in
                numeral(CountFrame.at(model.isPlaying ? model.currentPosition() : nil), in: geo.size)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(.black)
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { model.togglePlaying() }
        .gesture(DragGesture(minimumDistance: 40).onEnded { if $0.translation.height > 80 { dismiss() } })
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.ui(.title2, .bold)).foregroundStyle(.white.opacity(0.6))
                    .frame(width: 56, height: 56)
            }
            .accessibilityLabel("Close full screen")
            .padding()
        }
        .overlay(alignment: .bottom) {
            if !model.isPlaying {
                Text("Tap to play").font(.ui(.headline)).foregroundStyle(.white.opacity(0.45)).padding(.bottom, 48)
            }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: model.isPlaying ? "Stop" : "Play") { model.togglePlaying() }
    }

    private func numeral(_ frame: CountFrame?, in size: CGSize) -> some View {
        let f = frame?.intensity ?? 0
        return Text(frame?.label ?? " ")
            .font(.system(size: min(size.height * 0.6, size.width * 0.9), weight: .bold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.3)
            .frame(maxWidth: size.width * 0.92)
            .foregroundStyle(frame?.downbeat == true ? Theme.accentOnBlack : .white)
            .shadow(color: Theme.look == .glow && frame != nil ? (frame!.downbeat ? Theme.brass : .white).opacity(0.6 * f) : .clear,
                    radius: 30)
            .opacity(frame == nil ? 0 : 0.3 + 0.7 * f)
            .scaleEffect(1 + 0.08 * f)
            .accessibilityHidden(true)
    }
}
