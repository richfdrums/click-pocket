import SwiftUI

/// Click or Groove, full screen and the theme.
struct Header: View {
    @Environment(AppModel.self) private var model
    let showFullScreen: () -> Void
    let showTheme: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            WordChoice(selection: Binding(get: { model.mode }, set: { model.setMode($0) }),
                       options: AppModel.Mode.allCases, label: \.title, size: 26, style: .title)
            Spacer(minLength: 0)
            icon("arrow.up.left.and.arrow.down.right", label: "Full screen", action: showFullScreen)
            icon("circle.lefthalf.filled", label: "Theme", action: showTheme)
        }
        .frame(minHeight: FrameMetrics.rowHeight)
        .padding(.leading, FrameMetrics.margin)
        // The icons are narrower than their targets: this lines their ink up with the margin.
        .padding(.trailing, 13)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func icon(_ systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName).font(.system(size: 20, weight: .medium)).foregroundStyle(Theme.dim)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.quiet)
        .accessibilityLabel(label)
        .accessibilityShowsLargeContentViewer { Label(label, systemImage: systemName) }
    }
}

/// The preset in use and whether it's been changed since, or just "Library" with none. Tapping
/// it opens the library.
struct PresetRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    let showLibrary: () -> Void

    var body: some View {
        let preset = model.currentPreset
        // The largest text has no room beside the name, which wraps: the frame scrolls then.
        let stacked = textSize.isAccessibilitySize
        let words = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 8))
        Button(action: showLibrary) {
            HStack(alignment: stacked ? .firstTextBaseline : .center, spacing: 8) {
                Image(systemName: "music.note.list").foregroundStyle(Theme.dim)
                words {
                    Text(preset?.name ?? "Library").foregroundStyle(Theme.ivory).lineLimit(stacked ? nil : 1)
                        .multilineTextAlignment(.leading)
                    if model.isEdited {
                        Text("edited").foregroundStyle(Theme.dim).fixedSize()
                    }
                }
            }
            .font(.ui(size: 16, relativeTo: .callout, .medium))
            .frame(maxWidth: .infinity, minHeight: FrameMetrics.rowHeight, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.quiet)
        .padding(.horizontal, FrameMetrics.margin)
        .accessibilityLabel(preset.map { "Preset \($0.name)\(model.isEdited ? ", edited" : "")" } ?? "Library")
        .accessibilityHint("Opens the library")
    }
}
