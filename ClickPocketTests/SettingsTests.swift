import SwiftUI
import Testing
@testable import ClickPocket

struct SettingsWordsTests {
    private func click(_ meter: Meter, _ subdivision: Subdivision = .none, swing: Double = 0.5, grouping: [Int]? = nil) -> String {
        var c = BasicClick()
        c.setMeter(meter)
        if let grouping { c.setGrouping(grouping) }
        c.setSubdivision(subdivision)
        c.swing = swing
        return text(SettingsWords(c, gap: Gap()).rhythm)
    }

    private func groove(_ meter: Meter, _ steps: Int, bars: Int = 1, swing: Double = 0.5) -> String {
        var g = Groove()
        g.setMeter(meter)
        g.setResolution(steps)
        g.setBars(bars)
        g.swing = swing
        return text(SettingsWords(g, gap: Gap()).rhythm)
    }

    private func text(_ parts: [SettingsWords.Part]) -> String { parts.map(\.text).joined() }

    @Test func clickSubdivisions() {
        #expect(click(Meter(4, 4)) == "4/4, beats only")
        #expect(click(Meter(4, 4), .two) == "4/4 in 8ths, straight")
        #expect(click(Meter(4, 4), .three, swing: 0.62) == "4/4 in triplets")
        #expect(click(Meter(4, 4), .four, swing: 0.62) == "4/4 in 16ths, swung 62%")
        #expect(click(Meter(3, 2), .two) == "3/2 in quarters, straight")
        #expect(click(Meter(3, 2), .four) == "3/2 in 8ths, straight")
        #expect(click(Meter(7, 8)) == "7/8 as 2+2+3, beats only")
        #expect(click(Meter(7, 8), .two, swing: 0.75, grouping: [3, 2, 2]) == "7/8 as 3+2+2, in 16ths, swung 75%")
        #expect(click(Meter(5, 16)) == "5/16 as 2+3, beats only")
    }

    @Test func groupings() {
        #expect(click(Meter(3, 8), .two) == "3/8 in 16ths, straight")
        #expect(click(Meter(1, 8)) == "1/8, beats only")
        #expect(click(Meter(12, 8)) == "12/8 as 3+3+3+3, beats only")
        #expect(click(Meter(16, 8)) == "16/8 as 8 × 2, beats only")
        #expect(click(Meter(15, 16)) == "15/16 as 5 × 3, beats only")
        #expect(click(Meter(15, 8), grouping: [2, 2, 2, 2, 2, 2, 3]) == "15/8 as 2+2+2+2+2+2+3, beats only")
    }

    @Test func swungFromHalfAPercent() {
        #expect(click(Meter(4, 4), .two, swing: 0.504) == "4/4 in 8ths, straight")
        #expect(click(Meter(4, 4), .two, swing: 0.505) == "4/4 in 8ths, swung 51%")
    }

    @Test func grooves() {
        #expect(groove(Meter(4, 4), 2) == "4/4 in 8ths, 1 bar, straight")
        #expect(groove(Meter(4, 4), 3, bars: 2, swing: 0.6) == "4/4 in triplets, 2 bars")
        #expect(groove(Meter(16, 2), 2, bars: 2, swing: 0.75) == "16/2 in quarters, 2 bars, swung 75%")
        #expect(groove(Meter(7, 8), 1) == "7/8 in 8ths, 1 bar")
        #expect(groove(Meter(7, 16), 1) == "7/16 in 16ths, 1 bar")
    }

    @Test func gaps() {
        func gap(_ gap: Gap) -> String { text(SettingsWords(BasicClick(), gap: gap).gap) }
        #expect(gap(Gap()) == "Gap click off")
        #expect(gap(Gap(isOn: true, playBars: 3, muteBars: 1)) == "Gap: play 3 bars, mute 1")
        #expect(gap(Gap(isOn: true, playBars: 1, muteBars: 16)) == "Gap: play 1 bar, mute 16")
    }

    @Test func spoken() {
        var c = BasicClick()
        c.setMeter(Meter(7, 8))
        c.setSubdivision(.two)
        c.swing = 0.62
        #expect(SettingsWords(c, gap: Gap()).spoken == "7/8, grouped 2 2 3, in 16ths, swung 62 percent. Gap click off")
        #expect(SettingsWords(Groove(), gap: Gap(isOn: true, playBars: 3, muteBars: 1)).spoken
            == "4/4, in 8ths, 1 bar, straight. Gap: play 3 bars, mute 1")
    }
}

/// The sentence laid out in every theme's typeface, at both iPhone widths and beside Done.
@MainActor @Suite(.serialized)
struct SettingsSentenceTests {
    private let gap = Gap(isOn: true, playBars: 16, muteBars: 16)
    private let screens: [(width: CGFloat, height: CGFloat)] = [(393, 759), (375, 728), (375, 647)]

    private func inEveryTheme(_ check: (ThemeID) -> Void) {
        let before = Theme.id
        defer { Theme.current = Palette.of(before); Theme.id = before }
        for id in ThemeID.allCases {
            Theme.current = Palette.of(id)
            Theme.id = id
            check(id)
        }
    }

    private func height(_ words: SettingsWords, _ metrics: FrameMetrics, width: CGFloat) -> CGFloat {
        let view = SettingsSentence(words: words, metrics: metrics).dynamicTypeSize(.large)
        return UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: 1000)).height
    }

    /// How wide some words are on one line at full size.
    private func width(_ parts: [SettingsWords.Part], _ metrics: FrameMetrics) -> CGFloat {
        let line = parts.reduce(Text("")) { text, part in
            text + Text(part.text).font(.ui(size: metrics.compact ? 18 : 20, relativeTo: metrics.compact ? .headline : .title3,
                                            part.isValue ? .semibold : .regular))
        }
        return UIHostingController(rootView: line.lineLimit(1).fixedSize().dynamicTypeSize(.large))
            .sizeThatFits(in: CGSize(width: 1000, height: 1000)).width
    }

    @Test func theLongestClickTakesThreeLinesAndNoMore() {
        var c = BasicClick()
        c.setMeter(Meter(15, 8))
        c.setGrouping([2, 2, 2, 2, 2, 2, 3])
        c.setSubdivision(.two)
        c.swing = 0.75
        var sixteenths = BasicClick()
        sixteenths.setMeter(Meter(15, 16))
        sixteenths.setGrouping([2, 2, 2, 2, 2, 2, 3])
        inEveryTheme { theme in
            for screen in screens {
                let metrics = FrameMetrics(height: screen.height)
                for room in [screen.width - 82, screen.width - 96] {
                    #expect(height(SettingsWords(c, gap: gap), metrics, width: room) == (metrics.compact ? 70 : 88), "\(theme) \(room)")
                    for words in [SettingsWords(c, gap: gap), SettingsWords(sixteenths, gap: gap)] {
                        for line in [words.meter, words.steps, words.gap] {
                            #expect(width(line, metrics) <= room, "\(theme) \(room)")
                        }
                    }
                }
            }
        }
    }

    @Test func aShortClickTakesTwo() {
        inEveryTheme { theme in
            for screen in screens {
                let metrics = FrameMetrics(height: screen.height)
                #expect(height(SettingsWords(BasicClick(), gap: gap), metrics, width: screen.width - 96)
                    == (metrics.compact ? 48 : 60), "\(theme)")
            }
        }
    }

    @Test func theLongestGrooveFitsOneLineAtFourFifths() {
        var g = Groove()
        g.setMeter(Meter(16, 2))
        g.setBars(2)
        g.swing = 0.75
        let words = SettingsWords(g, gap: gap)
        inEveryTheme { theme in
            for screen in screens {
                let metrics = FrameMetrics(height: screen.height), room = screen.width - 96
                #expect(width(words.rhythm, metrics) * 0.8 <= room, "\(theme) \(room)")
                #expect(height(words, metrics, width: room) == (metrics.compact ? 48 : 60), "\(theme) \(room)")
            }
        }
    }
}

struct CountRowTests {
    @Test func theStepIsTheLastOneReached() {
        #expect(CountRow.step(at: 0, stepsPerBeat: 2, swing: 0.5) == 0)
        #expect(CountRow.step(at: 2.5, stepsPerBeat: 2, swing: 0.5) == 5)
        #expect(CountRow.step(at: 2.99, stepsPerBeat: 1, swing: 0.5) == 2)
        // Swung, the & comes late, and so does its light.
        #expect(CountRow.step(at: 2.6, stepsPerBeat: 2, swing: 0.66) == 4)
        #expect(CountRow.step(at: 2.67, stepsPerBeat: 2, swing: 0.66) == 5)
    }
}
