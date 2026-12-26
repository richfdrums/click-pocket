import SwiftUI

/// The kits to choose from, over the header, preset row and sentence: the groove stays in sight
/// and in use under it. A tap chooses one and the panel stays open. With large text the kits are
/// one per line, and the panel may grow as far as the tempo, then scrolls.
struct KitPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    let compact: Bool
    /// The height of what it covers.
    let cover: CGFloat
    let focus: AccessibilityFocusState<DrumKit?>.Binding
    let close: () -> Void

    /// The columns: 327 in all, the width inside the margins at 375.
    private static let columns: [CGFloat] = [148, 122, 57]
    /// The least room between a word and the next in its row. No wider, or "Modern rock" would
    /// be too much for its column at the default text size.
    private static let gap: CGFloat = 11

    var body: some View {
        ZStack(alignment: .top) {
            // At least as tall as what it covers; a swipe on what's spare closes it too.
            Color.clear.frame(maxHeight: cover).contentShape(Rectangle()).highPriorityGesture(swipeUp)
            VStack(spacing: 0) {
                title
                ViewThatFits(in: .vertical) {
                    kits.highPriorityGesture(swipeUp)
                    // A swipe up scrolls it, so only the title row closes it by swiping.
                    ScrollView { kits }.scrollIndicatorsFlash(onAppear: true)
                }
            }
        }
        .background {
            UnevenRoundedRectangle(bottomLeadingRadius: 28, bottomTrailingRadius: 28).fill(Theme.surface)
                .ignoresSafeArea(edges: .top)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Kit")
        .accessibilityAction(.escape, close)
    }

    private var swipeUp: some Gesture {
        DragGesture(minimumDistance: 20).onEnded {
            if $0.translation.height < -20, abs($0.translation.height) > abs($0.translation.width) { close() }
        }
    }

    private var title: some View {
        HStack(spacing: 8) {
            Text(model.groove.usesKitDrum ? "Kit" : "Kit: no pad uses it")
                .font(.ui(size: 16, relativeTo: .callout, .medium)).foregroundStyle(Theme.dim)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: close) {
                Text("Done").font(.ui(size: 18, relativeTo: .headline, .bold)).foregroundStyle(Theme.ivory)
                    .fixedSize()
                    .frame(minWidth: 52, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.quiet)
        }
        .padding(.leading, FrameMetrics.margin)
        .padding(.trailing, 12)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .highPriorityGesture(swipeUp)
    }

    /// In two rows, or one per line where a column is too narrow for its word and the gap.
    private var kits: some View {
        ViewThatFits(in: .horizontal) {
            VStack(alignment: .leading, spacing: 0) {
                row([.tight, .bap, .jazz])
                row([.modern, .eightOhEight])
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(DrumKit.allCases, id: \.self) { word($0, width: nil) }
            }
        }
        // On the outside: on the two rows it would hide that a word is too wide for them.
        .frame(maxWidth: Self.columns.reduce(0, +), alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, FrameMetrics.margin)
        .padding(.bottom, compact ? 4 : 0)
        .animation(.easeOut(duration: 0.12), value: model.groove.kit)
    }

    private func row(_ kits: [DrumKit]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(kits.enumerated()), id: \.element) { i, kit in
                word(kit, width: Self.columns[i], gap: i < kits.count - 1 ? Self.gap : 0)
            }
        }
    }

    private func word(_ kit: DrumKit, width: CGFloat?, gap: CGFloat = 0) -> some View {
        let on = kit == model.groove.kit
        let text = Text(kit.name)
        let size: CGFloat = compact ? 20 : 22
        return Button { model.chooseKit(kit) } label: {
            // Room for the bold word whichever is chosen, so nothing moves.
            ZStack(alignment: .leading) {
                text.font(.ui(size: size, relativeTo: .title3, .bold)).hidden()
                text.font(.ui(size: size, relativeTo: .title3, on ? .bold : .medium))
                    .foregroundStyle(on ? Theme.ivory : Theme.dim)
                    .overlay(alignment: .bottom) {
                        if on { Capsule().fill(Theme.ivory).frame(height: 2).offset(y: 4) }
                    }
            }
            .fixedSize(horizontal: width != nil, vertical: true)
            .padding(.trailing, gap)
            .frame(minWidth: width, maxWidth: width == nil ? .infinity : nil,
                   minHeight: compact ? 44 : 52, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.quiet)
        .accessibilityLabel(kit.name.spoken)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Text(kit.name) }
        .accessibilityFocused(focus, equals: kit)
    }
}

extension EnvironmentValues {
    /// How far down the screen the kit panel reaches, in global coordinates; 0 while it's shut.
    @Entry var kitPanelBottom: CGFloat = 0
}

extension View {
    /// Hides from VoiceOver what's mostly under the kit panel. What shows stays in reach.
    func hiddenUnderKitPanel() -> some View { modifier(HiddenUnderKitPanel()) }
}

private struct HiddenUnderKitPanel: ViewModifier {
    @Environment(\.kitPanelBottom) private var bottom
    @State private var middle = CGFloat.infinity

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).midY }) { middle = $0 }
            // Not `accessibilityHidden(covered)`: false would show what's hidden inside.
            .accessibilityHidden(true, isEnabled: middle < bottom)
    }
}
