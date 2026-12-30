import SwiftUI

/// The settings behind the sentence, over the top of the frame: the meter, the steps in a beat,
/// swing and the gap click. Changes apply at once. The tempo and transport stay in use under it.
/// It's as tall as its rows, which scroll where they don't fit.
struct SettingsPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    let metrics: FrameMetrics
    let sentenceFocus: AccessibilityFocusState<Bool>.Binding
    let close: () -> Void
    /// Once it has slid in: a flash of the scroll indicators before that isn't seen.
    @State private var isOpen = false

    var body: some View {
        VStack(spacing: 0) {
            // The largest text could fill the panel with the sentence, so there it scrolls too.
            if textSize.isAccessibilitySize {
                done.frame(maxWidth: .infinity, alignment: .trailing)
                ScrollView {
                    VStack(spacing: 0) {
                        sentence.padding(.trailing, FrameMetrics.margin)
                        rows
                    }
                }
                // It can open on the sentence alone: this shows there's more.
                .scrollIndicatorsFlash(trigger: isOpen)
            } else {
                HStack(spacing: 8) {
                    sentence
                    done
                }
                ViewThatFits(in: .vertical) {
                    rows
                    ScrollView { rows }.scrollIndicatorsFlash(trigger: isOpen)
                }
            }
            grabber
        }
        .background {
            UnevenRoundedRectangle(bottomLeadingRadius: 28, bottomTrailingRadius: 28).fill(Theme.surface)
                .ignoresSafeArea(edges: .top)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, close)
        .task {
            try? await Task.sleep(for: .seconds(0.35))
            isOpen = true
        }
    }

    private var sentence: some View {
        SettingsSentence(words: model.settingsWords, metrics: metrics)
            .accessibilityFocused(sentenceFocus)
            .padding(.leading, FrameMetrics.margin)
    }

    private var done: some View {
        Button(action: close) {
            Text("Done").font(.ui(size: 18, relativeTo: .headline, .bold)).foregroundStyle(Theme.ivory)
                .fixedSize()
                .frame(minWidth: 52, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.quiet)
        .padding(.trailing, 12)
    }

    private var grabber: some View {
        Capsule().fill(Theme.dim.opacity(0.5)).frame(width: 36, height: 5)
            .frame(maxWidth: .infinity)
            .frame(height: 24)
            // Wider below and at the sides, not above: that would take drags from the lowest row.
            .contentShape(GrabberShape())
            .gesture(DragGesture().onEnded { if $0.translation.height < -20 { close() } })
            .accessibilityHidden(true)
    }

    // MARK: Rows

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            meters
            beats.padding(.bottom, 4)
            switch model.mode {
            case .click: clickRows
            case .groove: grooveRows
            }
            swing.padding(.bottom, 4)
            SettingRow("Gap click") {
                Choices(label: "Gap click", options: [false, true], selection: model.gap.isOn, name: { $0 ? "On" : "Off" }) { on in
                    changeGap { $0.isOn = on }
                }
            }
            if model.gap.isOn { gapBars }
        }
    }

    private var meters: some View {
        Choices(label: "Meter", options: Meter.common, selection: model.meter, name: \.description, spread: true) {
            model.setMeter($0)
        }
        .padding(.horizontal, 14)
    }

    private var beats: some View {
        let meter = model.meter
        let count = SettingStepper(label: "Beats per bar", value: meter.beats, range: Meter.beatRange) {
            model.setMeter(Meter(model.meter.beats + $0, model.meter.unit))
        }
        let unit = Choices(label: "Note", options: Meter.units, selection: meter.unit, name: { "\($0)" }, spacing: 0) {
            model.setMeter(Meter(model.meter.beats, $0))
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                SettingLabel("Beats")
                Spacer(minLength: 0)
                count
                Spacer(minLength: 0)
                SettingLabel("/")
                unit
            }
            HStack(spacing: 0) {
                SettingLabel("Beats")
                Spacer(minLength: 0)
                count
                Spacer(minLength: 0)
                unit
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) { SettingLabel("Beats"); count }
                unit
            }
        }
        .padding(.leading, FrameMetrics.margin)
        .padding(.trailing, 14)
    }

    @ViewBuilder
    private var clickRows: some View {
        let click = model.click
        if click.meter.groupings.count > 1 {
            SettingRow("Grouping") {
                GroupingChoice(options: click.meter.groupings, selection: click.grouping) { g in
                    model.update { $0.setGrouping(g) }
                }
            }
            .padding(.bottom, 4)
        }
        let subdivisions = Subdivision.options(for: click.meter)
        if subdivisions.count > 1 {
            SettingRow("Subdivide") {
                Choices(label: "Subdivide", options: subdivisions, selection: click.subdivision, name: { $0.label(in: click.meter) }) { s in
                    model.update { $0.setSubdivision(s) }
                }
            }
            .padding(.bottom, 4)
        }
    }

    @ViewBuilder
    private var grooveRows: some View {
        let groove = model.groove
        SettingRow("Steps") {
            Choices(label: "Steps", options: Groove.resolutions(for: groove.meter), selection: groove.stepsPerPulse,
                    name: { Groove.resolutionLabel($0, in: groove.meter) }) { s in
                model.updateGroove { $0.setResolution(s) }
            }
        }
        .padding(.bottom, 4)
        SettingRow("Length") {
            Choices(label: "Length", options: Groove.barChoices, selection: groove.bars, name: { $0 == 1 ? "1 bar" : "\($0) bars" }) { b in
                model.updateGroove { $0.setBars(b) }
            }
        }
        .padding(.bottom, 4)
    }

    private var swing: some View {
        let isClick = model.mode == .click
        let value = isClick ? model.click.swing : model.groove.swing
        let swings = isClick ? model.click.subdivision.swings : model.groove.swings
        let percent = SettingsWords.percent(value)
        return SettingRow("Swing") {
            HStack(spacing: 12) {
                Fader(value: value, range: BasicClick.swingRange, home: BasicClick.swingRange.lowerBound,
                      spoken: percent.map { "\($0) percent" } ?? "Straight") { v in
                    if isClick { model.update { $0.swing = v } } else { model.updateGroove { $0.swing = v } }
                }
                .accessibilityLabel("Swing")
                // As wide as its widest, so the fader keeps its length.
                ZStack(alignment: .trailing) {
                    Text("Straight").hidden()
                    Text(percent.map { "\($0)%" } ?? "Straight").monospacedDigit()
                }
                .font(.ui(size: 16, relativeTo: .callout, .medium))
                .foregroundStyle(Theme.ivory)
                .fixedSize()
                .accessibilityHidden(true)
            }
            .padding(.trailing, 10)
        }
        .disabled(!swings)
        .opacity(swings ? 1 : 0.4)
    }

    private var gapBars: some View {
        let play = HStack(spacing: 0) {
            SettingLabel("Play")
            SettingStepper(label: "Bars played", value: model.gap.playBars, range: Gap.barRange) { by in
                changeGap { $0.playBars += by }
            }
        }
        let mute = HStack(spacing: 0) {
            SettingLabel("Mute")
            SettingStepper(label: "Bars muted", value: model.gap.muteBars, range: Gap.barRange) { by in
                changeGap { $0.muteBars += by }
            }
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                play
                Spacer(minLength: 0)
                mute
            }
            VStack(alignment: .leading, spacing: 0) {
                play
                mute
            }
        }
        .padding(.leading, FrameMetrics.margin)
        .padding(.trailing, 14)
    }

    private func changeGap(_ edit: (inout Gap) -> Void) {
        var gap = model.gap
        edit(&gap)
        model.setGap(gap)
    }
}

/// The grabber's touch area: 10 points past it below and at the sides, but not above.
private struct GrabberShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX - 10, y: rect.minY, width: rect.width + 20, height: rect.height + 10))
    }
}

/// A setting's name. VoiceOver hears it from the control.
private struct SettingLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.ui(size: 16, relativeTo: .callout, .medium)).foregroundStyle(Theme.dim)
            .fixedSize()
            .frame(minHeight: 44)
            .accessibilityHidden(true)
    }
}

/// A setting's name and its control beside it, or under it at the largest text sizes.
private struct SettingRow<Control: View>: View {
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .callout) private var labelWidth = 98
    let name: String
    let control: Control

    init(_ name: String, @ViewBuilder control: () -> Control) {
        self.name = name
        self.control = control()
    }

    var body: some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                                                  : AnyLayout(HStackLayout(spacing: 0))
        layout {
            SettingLabel(name).frame(minWidth: labelWidth, alignment: .leading)
            control.frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, FrameMetrics.margin)
        .padding(.trailing, 14)
    }
}

/// A setting's options as words, closer together where they don't fit, and on more lines where
/// that's not enough. `spread` spaces them over the whole width.
private struct Choices<Value: Hashable>: View {
    let label: String
    let options: [Value]
    let selection: Value
    let name: (Value) -> String
    var spacing: CGFloat = 18
    var spread = false
    let choose: (Value) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            if spread {
                HStack(spacing: 0) {
                    ForEach(options, id: \.self) { option in
                        if option != options.first { Spacer(minLength: 0) }
                        word(option)
                    }
                }
            } else {
                HStack(spacing: spacing) { words }
                HStack(spacing: min(spacing, 4)) { words }
            }
            WrappingRow(spacing: 8) { words }
        }
        .animation(.easeOut(duration: 0.12), value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private var words: some View {
        ForEach(options, id: \.self) { word($0) }
    }

    private func word(_ option: Value) -> some View {
        WordButton(text: name(option), on: option == selection, size: 17, style: .body, underlined: true) { choose(option) }
    }
}

/// The groupings of an odd meter. There can be dozens, so they scroll sideways, with the chosen
/// one in view.
private struct GroupingChoice: View {
    let options: [[Int]]
    let selection: [Int]
    let choose: ([Int]) -> Void

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    ForEach(options, id: \.self) { groups in
                        WordButton(text: SettingsWords.grouping(groups), on: groups == selection,
                                   size: 17, style: .body, underlined: true) { choose(groups) }
                            .accessibilityLabel(groups.map(String.init).joined(separator: " "))
                    }
                }
                .padding(.trailing, FrameMetrics.margin)
                .animation(.easeOut(duration: 0.12), value: selection)
            }
            // On to the panel's edge, so it shows there's more.
            .padding(.trailing, -14)
            .onAppear { scroll.scrollTo(selection) }
            .onChange(of: options) { scroll.scrollTo(selection) }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Grouping")
        }
    }
}

/// − n +, repeating while held. `change` gets −1 or 1, and adds it to the number as it is by
/// then: a held button goes on calling the closure it started with.
private struct SettingStepper: View {
    @ScaledMetric(relativeTo: .body) private var numberWidth = 28
    let label: String
    let value: Int
    let range: ClosedRange<Int>
    let change: (Int) -> Void

    var body: some View {
        HStack(spacing: 0) {
            RepeatButton(systemName: "minus", label: "Fewer", width: 44, height: 44, glyph: 18) { change(-1) }
                .disabled(value <= range.lowerBound)
            Text("\(value)").font(.ui(size: 17, relativeTo: .body, .bold)).monospacedDigit().foregroundStyle(Theme.ivory)
                .fixedSize()
                .frame(minWidth: numberWidth)
            RepeatButton(systemName: "plus", label: "More", width: 44, height: 44, glyph: 18) { change(1) }
                .disabled(value >= range.upperBound)
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment where value < range.upperBound: change(1)
            case .decrement where value > range.lowerBound: change(-1)
            default: break
            }
        }
    }
}

/// Lays its views out left to right, starting a new line where the next doesn't fit.
private struct WrappingRow: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, frames(subviews, width: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: .unspecified)
        }
    }

    private func frames(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0
        return subviews.map { view in
            let size = view.sizeThatFits(.unspecified)
            // Half a point of slack: the width comes back rounded.
            if x > 0, x + size.width > width + 0.5 {
                x = 0
                y += lineHeight
                lineHeight = 0
            }
            defer {
                x += size.width + spacing
                lineHeight = max(lineHeight, size.height)
            }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
}
