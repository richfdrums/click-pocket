import SwiftUI
import UIKit

/// The stage: a setlist's songs to step through on stage, black, with the current song's tempo big and
/// its beat lit. Previous, Play and Next are under the thumb; the song list is above them. It plays
/// through the engine at the song's own tempo and count, and the main screen's setup is untouched.
/// The screen stays awake.
///
/// The frame is drawn for Large text or less. From xLarge, or where the rows don't fit, the top row
/// and transport stay put and everything between scrolls as one.
struct StageView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            if let stage = model.stage {
                let compact = FrameMetrics(height: geo.size.height).compact
                let sizes = Sizes(compact: compact)
                let scrolls = textSize > .large || geo.size.height - sizes.fixed < 3 * FrameMetrics.rowHeight
                VStack(spacing: 0) {
                    TopRow(stage: stage) { model.closeStage() }
                    if scrolls {
                        ScrollView { scrollingRows(stage, sizes) }
                    } else {
                        fixedRows(stage, sizes)
                    }
                    Color.clear.frame(height: sizes.gap)
                    StageTransport(stage: stage, size: sizes.play)
                        .padding(.bottom, sizes.bottom)
                }
                .frame(maxWidth: FrameMetrics.maxWidth)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .contain)
            }
        }
        // Like the main frame, smaller text settings use Large.
        .dynamicTypeSize(DynamicTypeSize.large...)
        .background(Color.black.ignoresSafeArea())
        .statusBarHidden()
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: model.stage?.index) { old, new in
            guard old != nil, let new, let stage = model.stage else { return }
            var text = AttributedString("Song \(new + 1) of \(stage.songs.count), \(stage.song.name), \(stage.song.bpm) BPM")
            text.accessibilitySpeechAnnouncementPriority = .low
            AccessibilityNotification.Announcement(text).post()
        }
        .alert("Couldn't play", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.dismissError() } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    /// Heights of the rows, at full size and compact.
    struct Sizes {
        let compact: Bool
        var name: CGFloat { compact ? 60 : 76 }
        var tempo: CGFloat { compact ? 92 : 120 }
        var numeral: CGFloat { compact ? 100 : 128 }
        var unit: CGFloat { compact ? 20 : 24 }
        var beats: CGFloat { compact ? 34 : 40 }
        var next: CGFloat { compact ? 52 : 56 }
        var gap: CGFloat { compact ? 8 : 12 }
        var bottom: CGFloat { compact ? 8 : 12 }
        var play: CGFloat { compact ? 72 : 93 }
        /// Everything but the song list.
        var fixed: CGFloat { 2 * FrameMetrics.rowHeight + name + tempo + unit + beats + next + gap + play + bottom }
    }

    /// At Large and below: every row its own height, and the list takes what's left.
    private func fixedRows(_ stage: AppModel.Stage, _ s: Sizes) -> some View {
        VStack(spacing: 0) {
            SongName(song: stage.song, compact: s.compact).frame(height: s.name)
            Tempo(song: stage.song, numeral: s.numeral).frame(height: s.tempo)
            Unit(song: stage.song, compact: s.compact).frame(height: s.unit)
            BeatSegments(beats: stage.song.beats).frame(height: s.beats)
            NextUp(stage: stage, compact: s.compact).frame(height: s.next)
            CountWithRow(fits: true).frame(height: FrameMetrics.rowHeight)
            SongList(stage: stage).frame(maxHeight: .infinity)
        }
    }

    /// Larger text: the tempo, then the beat, then the name at accessibility sizes, so the number is in
    /// sight without scrolling.
    private func scrollingRows(_ stage: AppModel.Stage, _ s: Sizes) -> some View {
        VStack(spacing: 8) {
            if textSize.isAccessibilitySize {
                Tempo(song: stage.song, numeral: s.numeral).frame(height: s.tempo)
                Unit(song: stage.song, compact: s.compact)
                BeatSegments(beats: stage.song.beats).frame(height: s.beats)
                SongName(song: stage.song, compact: s.compact, wraps: true)
            } else {
                SongName(song: stage.song, compact: s.compact, wraps: true)
                Tempo(song: stage.song, numeral: s.numeral).frame(height: s.tempo)
                Unit(song: stage.song, compact: s.compact)
                BeatSegments(beats: stage.song.beats).frame(height: s.beats)
            }
            NextUp(stage: stage, compact: s.compact)
            CountWithRow(fits: false)
            SongList(stage: stage, scrolls: false)
        }
    }
}

private struct TopRow: View {
    let stage: AppModel.Stage
    let done: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(stage.name).font(.ui(size: 16, relativeTo: .callout, .medium)).foregroundStyle(Theme.dim)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(stage.index + 1) of \(stage.songs.count)")
                .font(.ui(size: 16, relativeTo: .callout, .medium)).monospacedDigit().foregroundStyle(Theme.ivory)
                .fixedSize()
            Button(action: done) {
                Text("Done").font(.ui(size: 18, relativeTo: .headline, .bold)).foregroundStyle(Theme.ivory)
                    .frame(width: 64, height: FrameMetrics.rowHeight, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.quiet)
            .accessibilityHint("Stops the click and leaves the stage")
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, FrameMetrics.margin)
        .frame(minHeight: FrameMetrics.rowHeight)
    }
}

private struct SongName: View {
    let song: Song
    let compact: Bool
    var wraps = false

    var body: some View {
        Text(song.name)
            .font(.ui(size: compact ? 25 : 28, relativeTo: .title, .bold))
            .foregroundStyle(Theme.ivory)
            .lineLimit(wraps ? nil : 2)
            .minimumScaleFactor(wraps ? 1 : 0.7)
            .multilineTextAlignment(.center)
            .padding(.horizontal, FrameMetrics.margin)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Now playing, \(song.name)")
            .accessibilityValue(song.spoken)
    }
}

private struct Tempo: View {
    let song: Song
    let numeral: CGFloat

    var body: some View {
        Text("\(song.bpm)")
            .font(Theme.numeral(.tempo, numeral)).monospacedDigit()
            .tracking(-0.045 * numeral)
            .foregroundStyle(Theme.ivory)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, FrameMetrics.margin)
            .accessibilityHidden(true)
    }
}

private struct Unit: View {
    let song: Song
    let compact: Bool

    var body: some View {
        Text(song.beats == Song.defaultBeats ? "BPM" : "BPM · \(song.beats) beats")
            .font(.ui(size: compact ? 15 : 17, relativeTo: .subheadline, .medium))
            .foregroundStyle(Theme.dim)
            .lineLimit(1)
            .accessibilityHidden(true)
    }
}

/// One segment per beat of the count, beat 1 taller so the accent shows at rest. The beat playing is
/// lit at once and fades out in 0.12 s; nothing is lit when stopped.
private struct BeatSegments: View {
    @Environment(AppModel.self) private var model
    let beats: Int

    var body: some View {
        TimelineView(.animation(paused: !model.isPlaying)) { _ in
            let now = model.isPlaying ? model.currentPosition().flatMap { $0.pulse >= 0 ? min(Int($0.pulse), beats - 1) : nil } : nil
            HStack(spacing: 6) {
                ForEach(0..<beats, id: \.self) { i in
                    let lit = now == i
                    Capsule()
                        .fill(lit ? Theme.live : Theme.dim.opacity(0.35))
                        .frame(height: i == 0 ? 20 : 12)
                        .animation(lit ? nil : .easeOut(duration: 0.12), value: lit)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .padding(.horizontal, FrameMetrics.margin)
        .accessibilityHidden(true)
    }
}

private struct NextUp: View {
    let stage: AppModel.Stage
    let compact: Bool

    var body: some View {
        VStack(spacing: 2) {
            if stage.hasNext {
                let next = stage.songs[stage.index + 1]
                Text("Next").font(.ui(size: 14, relativeTo: .footnote, .medium)).foregroundStyle(Theme.dim)
                HStack(spacing: 12) {
                    Text(next.name).font(.ui(size: 20, relativeTo: .title3, .semibold)).foregroundStyle(Theme.ivory).lineLimit(1)
                    Text("\(next.bpm)").font(.ui(size: 20, relativeTo: .title3, .medium)).monospacedDigit().foregroundStyle(Theme.dim)
                        .fixedSize()
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Next, \(next.name), \(next.bpm) BPM")
            } else {
                Text("Last song").font(.ui(size: 20, relativeTo: .title3, .medium)).foregroundStyle(Theme.dim)
            }
        }
        .padding(.horizontal, FrameMetrics.margin)
        .frame(maxWidth: .infinity)
    }
}

/// "Count with" Click or Voice, the stage's one choice for the whole app. With Voice chosen, the voice's name
/// is at the right end, dim, with a chevron, and opens the Voice sheet.
///
/// In the fixed frame (`fits`) it is one line, 44 tall, and the name gives way. Where everything scrolls it
/// is stacked when the line doesn't fit, or at accessibility sizes: the words one to a line.
private struct CountWithRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var choosing = false
    let fits: Bool

    var body: some View {
        Group {
            if fits {
                line
            } else if textSize.isAccessibilitySize {
                stacked
            } else {
                ViewThatFits(in: .horizontal) {
                    line
                    stacked
                }
            }
        }
        .padding(.horizontal, FrameMetrics.margin)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) { Rectangle().fill(Theme.dim.opacity(0.28)).frame(height: 1) }
        .sheet(isPresented: $choosing) { VoiceSheet().presentationDetents([.medium, .large]) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Count with")
    }

    private var label: some View {
        Text("Count with").font(.ui(size: 16, relativeTo: .callout, .medium)).foregroundStyle(Theme.dim)
            .lineLimit(1)
            .accessibilityHidden(true)
    }

    private var click: some View {
        WordButton(text: "Click", on: model.countWith == .click, size: 18, style: .headline, alignment: .leading) {
            model.setCountWith(.click)
        }
    }

    private var voice: some View {
        WordButton(text: "Voice", on: model.countWith == .voice, size: 18, style: .headline, alignment: .leading) {
            model.setCountWith(.voice)
        }
        .disabled(model.countVoice == nil)
    }

    private var line: some View {
        HStack(spacing: 16) {
            label.fixedSize()
            click
            voice
            Spacer(minLength: 8)
            if model.countWith == .voice { voiceName }
        }
        .lineLimit(1)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 0) {
            label.frame(minHeight: FrameMetrics.rowHeight, alignment: .leading)
            click
            voice
            if model.countWith == .voice { voiceName }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The voice in use, or what is happening to it, with a chevron: it opens the Voice sheet.
    private var voiceName: some View {
        let voice = model.countVoice
        let status = voice.map { model.voices.status(of: $0) } ?? .missing
        return Button { choosing = true } label: {
            HStack(spacing: 4) {
                Text(status.words(voice?.name ?? "")).font(.ui(size: 16, relativeTo: .callout, .medium))
                    .foregroundStyle(Theme.dim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.dim)
            }
            .frame(minHeight: FrameMetrics.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.quiet)
        .accessibilityLabel("Voice, \(voice?.name ?? "none")")
        .accessibilityValue(status.spoken)
        .accessibilityHint("Opens the list of voices")
    }
}

/// The songs, the current one in ivory and bold with a bar at its left; tap one to go to it. It
/// scrolls the current song to the middle.
private struct SongList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let stage: AppModel.Stage
    /// False inside a scroll view that scrolls everything.
    var scrolls = true

    var body: some View {
        if scrolls {
            ScrollViewReader { proxy in
                ScrollView { rows }
                    .onChange(of: stage.index) { scroll(proxy, animated: true) }
                    .onAppear { scroll(proxy, animated: false) }
            }
            .overlay(alignment: .top) { Rectangle().fill(Theme.dim.opacity(0.28)).frame(height: 1) }
        } else {
            rows
        }
    }

    private var rows: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(stage.songs.enumerated()), id: \.element.id) { i, song in
                let current = i == stage.index
                Button { model.goToSong(i) } label: {
                    HStack(spacing: 10) {
                        Text("\(i + 1)").font(.ui(size: 15, relativeTo: .subheadline, .medium)).monospacedDigit()
                            .frame(width: 28, alignment: .leading)
                        Text(song.name).lineLimit(textLimit).frame(maxWidth: .infinity, alignment: .leading)
                        Text("\(song.bpm)").font(.ui(size: 17, relativeTo: .body, .semibold)).monospacedDigit()
                    }
                    .font(.ui(size: 17, relativeTo: .body, current ? .bold : .medium))
                    .foregroundStyle(current ? Theme.ivory : Theme.dim)
                    .padding(.horizontal, FrameMetrics.margin)
                    .frame(minHeight: FrameMetrics.rowHeight)
                    .overlay(alignment: .leading) {
                        if current { Capsule().fill(Theme.ivory).frame(width: 3, height: 24).padding(.leading, 12) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.quiet)
                .id(song.id)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Song \(i + 1) of \(stage.songs.count), \(song.name)")
                .accessibilityValue(song.spoken)
                .accessibilityHint("Goes to this song")
                .accessibilityAddTraits(current ? [.isButton, .isSelected] : .isButton)
            }
        }
    }

    @Environment(\.dynamicTypeSize) private var textSize
    private var textLimit: Int? { textSize.isAccessibilitySize ? nil : 1 }

    private func scroll(_ proxy: ScrollViewProxy, animated: Bool) {
        let id = stage.song.id
        if animated && !reduceMotion {
            withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .center) }
        } else {
            proxy.scrollTo(id, anchor: .center)
        }
    }
}

private struct StageTransport: View {
    @Environment(AppModel.self) private var model
    let stage: AppModel.Stage
    let size: CGFloat

    var body: some View {
        HStack(spacing: 6) {
            Button { model.previousSong() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left")
                    Text("Previous")
                }
                .modifier(SideLabel())
            }
            .buttonStyle(.quiet)
            .disabled(!stage.hasPrevious)
            .accessibilityLabel("Previous song")

            Button { model.togglePlaying() } label: {
                Image(systemName: model.isPlaying ? "stop.fill" : "play.fill")
                    .font(.system(size: size * 0.4))
                    .transaction { $0.animation = nil }
                    .offset(x: model.isPlaying ? 0 : size * 0.025)
                    .foregroundStyle(Theme.onLive)
                    .frame(width: size, height: size)
                    .background(Circle().fill(Theme.live))
                    .contentShape(Circle())
            }
            .buttonStyle(.quiet)
            .accessibilityLabel(model.isPlaying ? "Stop" : "Play")

            Button { model.nextSong() } label: {
                HStack(spacing: 6) {
                    Text("Next")
                    Image(systemName: "chevron.right")
                }
                .modifier(SideLabel())
            }
            .buttonStyle(.quiet)
            .disabled(!stage.hasNext)
            .accessibilityLabel("Next song")
        }
        .frame(height: size)
        .padding(.horizontal, 8)
        .foregroundStyle(Theme.ivory)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

private struct SideLabel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.ui(size: 20, relativeTo: .title3, .semibold))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
    }
}
