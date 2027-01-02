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
/// it opens the library. In Groove, the kit is at the other end of the row, or under it where
/// large text leaves the preset's name too little room.
struct PresetRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    let kitFocus: AccessibilityFocusState<Bool>.Binding
    let showKit: () -> Void
    let showLibrary: () -> Void

    /// The least of the preset's name beside the kit, above the default text size.
    private static let leastName: CGFloat = 96

    var body: some View {
        if model.mode == .click {
            library.padding(.horizontal, FrameMetrics.margin)
        } else if textSize <= .large {
            oneLine
        } else if textSize.isAccessibilitySize {
            twoLines
        } else {
            ViewThatFits(in: .horizontal) {
                oneLine
                twoLines
            }
        }
    }

    private var oneLine: some View {
        HStack(spacing: 0) {
            library.padding(.leading, FrameMetrics.margin)
            kitButton(leading: 12, wraps: false)
        }
    }

    private var twoLines: some View {
        VStack(alignment: .leading, spacing: 0) {
            library.padding(.horizontal, FrameMetrics.margin)
            kitButton(leading: FrameMetrics.margin, wraps: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var library: some View {
        let preset = model.currentPreset
        // The largest text has no room beside the name, which wraps: the frame scrolls then.
        let stacked = textSize.isAccessibilitySize
        let words = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 8))
        return Button(action: showLibrary) {
            HStack(alignment: stacked ? .firstTextBaseline : .center, spacing: 8) {
                Image(systemName: "music.note.list").foregroundStyle(Theme.dim)
                words {
                    IdealWidth(most: stacked ? .infinity : Self.leastName) {
                        Text(preset?.name ?? "Library").foregroundStyle(Theme.ivory).lineLimit(stacked ? nil : 1)
                            .multilineTextAlignment(.leading)
                    }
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
        .accessibilityLabel(preset.map { "Preset \($0.name)\(model.isEdited ? ", edited" : "")" } ?? "Library")
        .accessibilityHint("Opens the library")
    }

    /// The groove's kit. Its target runs from `leading` before the name to the screen's edge.
    private func kitButton(leading: CGFloat, wraps: Bool) -> some View {
        let name = model.groove.kit.name
        return Button(action: showKit) {
            HStack(spacing: 8) {
                (Text(name).font(.ui(size: 16, relativeTo: .callout, .semibold)).foregroundStyle(Theme.ivory)
                    + Text(" kit").font(.ui(size: 16, relativeTo: .callout, .medium)).foregroundStyle(Theme.dim))
                    .fixedSize(horizontal: !wraps, vertical: true)
                Image(systemName: "chevron.down").font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.dim)
                    .frame(width: 22)
            }
            .frame(minHeight: FrameMetrics.rowHeight)
            .padding(.leading, leading)
            .padding(.trailing, FrameMetrics.margin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.quiet)
        .accessibilityLabel("Kit")
        .accessibilityValue(name.spoken)
        .accessibilityHint("Chooses the drum kit")
        .accessibilityFocused(kitFocus)
    }
}

/// Its view, asking for no more than `most` when it's asked how wide it would like to be: a
/// name that truncates then counts as fitting while it gets that much.
private struct IdealWidth: Layout {
    let most: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        var size = subviews[0].sizeThatFits(proposal)
        if proposal.width == nil { size.width = min(size.width, most) }
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
