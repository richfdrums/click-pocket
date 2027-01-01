import SwiftUI

/// The frame both modes share: Click or Groove at the top, the preset in use under it, the
/// mode's own controls in the middle, and the tempo and transport at the bottom. Both play
/// through the same engine, tempo and gap.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // A `-sheet library` (or setlists, sounds, theme or settings) launch argument opens it (for screenshots).
    @State private var sheet = UserDefaults.standard.string(forKey: "sheet").flatMap { $0 == "setlists" ? .library : Sheet(rawValue: $0) }
    // A `-surface pads` launch argument opens the groove on the pads (for screenshots).
    @State private var surface = GrooveView.Surface(rawValue: UserDefaults.standard.string(forKey: "surface")?.capitalized ?? "") ?? .steps
    @State private var showFullScreen = false
    @State private var showSettings = UserDefaults.standard.string(forKey: "sheet") == "settings"
    @State private var showKit = UserDefaults.standard.string(forKey: "sheet") == "kit"
    /// The height of the header, preset row and sentence, which the kit panel covers.
    @State private var topHeight: CGFloat = 0
    /// Where the kit panel starts and how tall it is, for what it covers past that.
    @State private var upperY: CGFloat = 0
    @State private var panelHeight: CGFloat = 0
    @AccessibilityFocusState private var onKitButton: Bool
    @AccessibilityFocusState private var onKit: DrumKit?
    @AccessibilityFocusState private var onSentence: Bool
    @AccessibilityFocusState private var onPanelSentence: Bool

    private enum Sheet: String, Identifiable {
        case library, sounds, theme
        var id: String { rawValue }
    }

    var body: some View {
        GeometryReader { geo in
            let metrics = FrameMetrics(height: geo.size.height, largeText: textSize > .large)
            VStack(spacing: 0) {
                upper(metrics)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .opacity(showSettings ? 0 : 1)
                    .allowsHitTesting(!showSettings)
                    // Not `accessibilityHidden(showSettings)`: false would show what's hidden inside.
                    .accessibilityHidden(true, isEnabled: showSettings)
                    .overlay(alignment: .top) { settings(metrics, in: geo) }
                    .overlay(alignment: .top) { kitPanel(metrics, in: geo) }
                    .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).minY }) { upperY = $0 }
                    .environment(\.kitPanelBottom, showKit ? upperY + panelHeight : 0)
                Transport(metrics: metrics, showSounds: { sheet = .sounds })
            }
            .frame(maxWidth: FrameMetrics.maxWidth)
            .frame(maxWidth: .infinity)
        }
        // Naming a preset mustn't squeeze the frame behind the library.
        .ignoresSafeArea(.keyboard)
        // The frame is made for the default text size: smaller settings use that too.
        .dynamicTypeSize(DynamicTypeSize.large...)
        .background(ThemedBackground())
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .library: LibrarySheet()
            case .sounds: SoundsSheet().presentationDetents([.fraction(0.65), .large])
            case .theme: ThemeSheet().presentationDetents([.medium, .large])
            }
        }
        .onChange(of: sheet) {
            guard sheet != nil else { return }
            if showSettings { setSettings(false) }
            if showKit { setKitPanel(false) }
        }
        .onChange(of: showFullScreen) {
            guard showFullScreen else { return }
            if showSettings { setSettings(false) }
            if showKit { setKitPanel(false) }
        }
        .onChange(of: model.mode) { if showKit { setKitPanel(false) } }
        .fullScreenCover(isPresented: $showFullScreen) { FullScreenClickView() }
        .alert("Couldn't play", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.dismissError() } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    /// The pads never scroll: it would delay hits.
    private var padsStay: Bool { model.mode == .groove && surface == .pads }

    /// Everything above the tempo.
    @ViewBuilder
    private func upper(_ metrics: FrameMetrics) -> some View {
        if metrics.scrolls && padsStay {
            VStack(spacing: 0) {
                // It takes what it needs, down to the pads' least height.
                MoreBelowScroll { top(metrics) }
                    .layoutPriority(1)
                middle(metrics).padding(.top, 8)
            }
        } else if metrics.scrolls {
            ScrollView {
                VStack(spacing: 0) {
                    top(metrics)
                    middle(metrics)
                }
            }
        } else {
            VStack(spacing: 0) {
                top(metrics)
                middle(metrics)
            }
        }
    }

    @ViewBuilder
    private func top(_ metrics: FrameMetrics) -> some View {
        VStack(spacing: 0) {
            topRows(metrics)
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { topHeight = $0 }
        // Under the kit panel. The grid and pads stay in use.
        .allowsHitTesting(!showKit)
        .accessibilityHidden(true, isEnabled: showKit)
    }

    @ViewBuilder
    private func topRows(_ metrics: FrameMetrics) -> some View {
        Header(showFullScreen: { showFullScreen = true }, showTheme: { sheet = .theme })
        PresetRow(kitFocus: $onKitButton, showKit: { setKitPanel(true) }, showLibrary: { sheet = .library })
        Button { setSettings(true) } label: {
            // Above pads that stay, only the first line may be in sight: the chevron is on it.
            HStack(alignment: metrics.scrolls && padsStay ? .firstTextBaseline : .center, spacing: 12) {
                SettingsSentence(words: model.settingsWords, metrics: metrics)
                Image(systemName: "chevron.down").font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.dim)
                    .frame(width: 22)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.quiet)
        .padding(.horizontal, FrameMetrics.margin)
        .accessibilityHint("Opens settings")
        .accessibilityFocused($onSentence)
    }

    @ViewBuilder
    private func middle(_ metrics: FrameMetrics) -> some View {
        switch model.mode {
        case .click: BasicClickView(scrolls: metrics.scrolls)
        case .groove:
            GrooveView(surface: $surface, compact: metrics.compact) { if showKit { setKitPanel(false) } }
        }
    }

    /// The settings panel, and the count under it so the beat stays in sight.
    private func settings(_ metrics: FrameMetrics, in geo: GeometryProxy) -> some View {
        VStack(spacing: 0) {
            if showSettings {
                SettingsPanel(metrics: metrics, sentenceFocus: $onPanelSentence) { setSettings(false) }
                    .layoutPriority(1)
                    // Its rows slide with it, rather than waiting in place for it.
                    .geometryGroup()
                    .transition(reduceMotion ? .opacity : .offset(y: -geo.size.height))
                count(metrics)
                    .padding(.horizontal, FrameMetrics.margin)
                    // Centred between the panel and the tempo, which starts a gap below this.
                    .frame(minHeight: metrics.countRoom - metrics.upperGap, maxHeight: .infinity)
                    .offset(y: metrics.upperGap / 2)
                    .transition(.opacity)
            }
        }
    }

    /// The kit panel, over the top of the frame and no further down than the tempo.
    private func kitPanel(_ metrics: FrameMetrics, in geo: GeometryProxy) -> some View {
        VStack(spacing: 0) {
            if showKit {
                KitPanel(compact: metrics.compact, cover: topHeight, focus: $onKit) { setKitPanel(false) }
                    .geometryGroup()
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { panelHeight = $0 }
                    .transition(reduceMotion ? .opacity : .offset(y: -geo.size.height))
                    .task {
                        // Once it has slid in, or VoiceOver doesn't find it.
                        try? await Task.sleep(for: .seconds(0.35))
                        onKit = model.groove.kit
                    }
            }
        }
    }

    private func setKitPanel(_ show: Bool) {
        withAnimation(.easeOut(duration: reduceMotion ? 0.15 : 0.3)) {
            showKit = show
        } completion: {
            if !show, sheet == nil, !showFullScreen { onKitButton = true }
        }
    }

    private func count(_ metrics: FrameMetrics) -> CountRow {
        switch model.mode {
        case .click:
            let click = model.click
            return CountRow(beats: click.meter.beats, stepsPerBeat: click.subdivision.stepsPerPulse, swing: click.swing,
                            gapsBefore: click.groupStarts.subtracting([0]), compact: metrics.compact)
        case .groove:
            return CountRow(groove: model.groove, compact: metrics.compact)
        }
    }

    private func setSettings(_ show: Bool) {
        withAnimation(.easeOut(duration: reduceMotion ? 0.15 : 0.3)) {
            showSettings = show
        } completion: {
            // VoiceOver goes to the sentence that's now in sight, unless a sheet has come up.
            guard sheet == nil, !showFullScreen else { return }
            if show { onPanelSentence = true } else { onSentence = true }
        }
    }
}

/// A scroll view no taller than its content, which fades out at the bottom while there's more
/// of it below.
private struct MoreBelowScroll<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 0
    @State private var more = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) { content }
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
        }
        .frame(maxHeight: height > 0 ? height : nil)
        .onScrollGeometryChange(for: Bool.self) { $0.contentSize.height - $0.visibleRect.maxY > 1 } action: { _, more in
            self.more = more
        }
        .scrollIndicatorsFlash(onAppear: true)
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, more ? .clear : .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: 32)
            }
        }
    }
}
