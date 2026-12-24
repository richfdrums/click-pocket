import SwiftUI

/// The frame both modes share: Click or Groove at the top, the preset in use under it, the
/// mode's own controls in the middle, and the tempo and transport at the bottom. Both play
/// through the same engine, tempo and gap.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    // A `-sheet library` (or sounds, or theme) launch argument opens it (for screenshots).
    @State private var sheet = UserDefaults.standard.string(forKey: "sheet").flatMap(Sheet.init)
    // A `-surface pads` launch argument opens the groove on the pads (for screenshots).
    @State private var surface = GrooveView.Surface(rawValue: UserDefaults.standard.string(forKey: "surface")?.capitalized ?? "") ?? .steps
    @State private var showFullScreen = false

    private enum Sheet: String, Identifiable {
        case library, sounds, theme
        var id: String { rawValue }
    }

    var body: some View {
        GeometryReader { geo in
            let metrics = FrameMetrics(height: geo.size.height, largeText: textSize > .large)
            VStack(spacing: 0) {
                if metrics.scrolls {
                    ScrollView {
                        VStack(spacing: 0) {
                            top
                            switch model.mode {
                            case .click: BasicClickView(frameScrolls: true)
                            case .groove:
                                if surface == .steps { GroovePattern(surface: $surface) }
                                GrooveSettings()
                            }
                        }
                    }
                    // The pads never scroll: it would delay hits.
                    if model.mode == .groove && surface == .pads {
                        GroovePattern(surface: $surface).padding(.top, 8)
                    }
                } else {
                    top
                    Group {
                        switch model.mode {
                        case .click: BasicClickView(frameScrolls: false)
                        case .groove: GrooveView(surface: $surface)
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                }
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
            case .sounds: SoundsSheet().presentationDetents([.medium, .large])
            case .theme: ThemeSheet().presentationDetents([.medium, .large])
            }
        }
        .fullScreenCover(isPresented: $showFullScreen) { FullScreenClickView() }
        .alert("Couldn't play", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.dismissError() } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    @ViewBuilder
    private var top: some View {
        Header(showFullScreen: { showFullScreen = true }, showTheme: { sheet = .theme })
        PresetRow { sheet = .library }
    }
}
