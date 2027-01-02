import SwiftUI

/// A mode's settings in words: the rhythm ("7/8 as 2+2+3, in 16ths, swung 62%"), then the gap
/// click.
struct SettingsWords: Equatable {
    struct Part: Equatable {
        let text: String
        /// A setting's value, which stands out from the words that link them.
        let isValue: Bool
    }

    /// The rhythm in two halves, for when it needs two lines.
    let meter: [Part]
    let steps: [Part]
    let gap: [Part]
    /// Whether the rhythm may take two lines. The groove's can't: its grid has no height to give.
    let breaks: Bool
    /// The same for VoiceOver, without the signs it would misread.
    let spoken: String

    init(_ click: BasicClick, gap: Gap) {
        let groups = click.grouping.count > 1 ? click.grouping : []
        let subdivision = click.subdivision == .none ? nil : click.subdivision.label(in: click.meter).lowercased()
        let swing = click.subdivision.swings ? click.swing : nil
        // A comma follows the meter, unless "in" does: "4/4 in 8ths" but "4/4, beats only".
        meter = [.value(click.meter.description)]
            + (groups.isEmpty ? [] : [.link(" as "), .value(Self.grouping(groups))])
            + (groups.isEmpty && subdivision != nil ? [] : [.link(",")])
        steps = subdivision.map { [.link("in "), .value($0)] + Self.swing(swing) } ?? [.link("beats only")]
        breaks = true
        self.gap = Self.gap(gap)
        spoken = [click.meter.description,
                  groups.isEmpty ? nil : "grouped " + groups.map(String.init).joined(separator: " "),
                  subdivision.map { "in \($0)" } ?? "beats only"]
            .compactMap { $0 }.joined(separator: ", ") + Self.spoken(swing, gap)
    }

    init(_ groove: Groove, gap: Gap) {
        let resolution = Groove.resolutionLabel(groove.stepsPerPulse, in: groove.meter).lowercased()
        let bars = groove.bars == 1 ? "1 bar" : "\(groove.bars) bars"
        let swing = groove.swings ? groove.swing : nil
        meter = [.value(groove.meter.description)]
        steps = [.link("in "), .value(resolution), .link(", "), .value(bars)] + Self.swing(swing)
        breaks = false
        self.gap = Self.gap(gap)
        spoken = "\(groove.meter.description), in \(resolution), \(bars)" + Self.spoken(swing, gap)
    }

    var rhythm: [Part] { meter + [.link(" ")] + steps }

    /// "2+2+3", or "8 × 2" for a long run of equal groups.
    static func grouping(_ groups: [Int]) -> String {
        if groups.count >= 5, Set(groups).count == 1 { return "\(groups.count) × \(groups[0])" }
        return groups.map(String.init).joined(separator: "+")
    }

    /// How far toward triplets, as "62%", or nil when it's as good as straight.
    static func percent(_ swing: Double) -> Int? {
        swing < 0.505 ? nil : Int((swing * 100).rounded())
    }

    private static func swing(_ swing: Double?) -> [Part] {
        guard let swing else { return [] }
        return percent(swing).map { [.link(", swung "), .value("\($0)%")] } ?? [.link(", straight")]
    }

    private static func gap(_ gap: Gap) -> [Part] {
        guard gap.isOn else { return [.link("Gap click off")] }
        return [.link("Gap: play "), .value("\(gap.playBars)"), .link(gap.playBars == 1 ? " bar, mute " : " bars, mute "),
                .value("\(gap.muteBars)")]
    }

    private static func spoken(_ swing: Double?, _ gap: Gap) -> String {
        let swung = swing.map { percent($0).map { ", swung \($0) percent" } ?? ", straight" } ?? ""
        return swung + ". " + Self.gap(gap).map(\.text).joined()
    }
}

extension SettingsWords.Part {
    static func value(_ text: String) -> Self { .init(text: text, isValue: true) }
    static func link(_ text: String) -> Self { .init(text: text, isValue: false) }
}

/// The settings as a sentence: the rhythm on one line, or two when it doesn't fit, then the gap.
struct SettingsSentence: View {
    let words: SettingsWords
    let metrics: FrameMetrics

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if words.breaks {
                ViewThatFits(in: .horizontal) {
                    line(words.rhythm)
                    VStack(alignment: .leading, spacing: 0) {
                        line(words.meter)
                        line(words.steps)
                    }
                }
            } else {
                // Large text wraps instead: the frame scrolls then.
                line(words.rhythm).lineLimit(metrics.scrolls ? nil : 1).minimumScaleFactor(0.8)
            }
            line(words.gap)
        }
        .padding(.vertical, 2)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement()
        .accessibilityLabel("Settings")
        .accessibilityValue(words.spoken)
    }

    private func line(_ parts: [SettingsWords.Part]) -> some View {
        parts.reduce(Text("")) { text, part in
            // A value stays whole where large text wraps.
            text + Text(part.isValue ? part.text.replacingOccurrences(of: " ", with: "\u{A0}") : part.text)
                .font(metrics.compact ? .ui(size: 18, relativeTo: .headline, part.isValue ? .semibold : .regular)
                                      : .ui(size: 20, relativeTo: .title3, part.isValue ? .semibold : .regular))
                .foregroundStyle(part.isValue ? Theme.ivory : Theme.dim)
        }
        .multilineTextAlignment(.leading)
        // Its own line is a little taller. Large text takes what it needs.
        .fixedSize(horizontal: false, vertical: true)
        .frame(height: metrics.scrolls ? nil : metrics.compact ? 22 : 28)
    }
}

extension AppModel {
    /// The settings of whichever mode is showing, in words.
    var settingsWords: SettingsWords {
        mode == .click ? SettingsWords(click, gap: gap) : SettingsWords(groove, gap: gap)
    }
}
