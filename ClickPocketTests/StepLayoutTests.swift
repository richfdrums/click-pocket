import SwiftUI
import Testing
@testable import ClickPocket

struct StepLayoutTests {
    /// The room between the margins at 393 and 375 wide.
    private let widths: [CGFloat] = [345, 327]

    @Test func stepsFillTheWidthOrScroll() {
        for width in widths {
            for beats in Meter.beatRange {
                for unit in Meter.units {
                    for perBeat in Groove.resolutions(for: Meter(beats, unit)) {
                        let layout = StepLayout(steps: beats * perBeat, width: width)
                        #expect(layout.cell >= 14)
                        #expect(abs(layout.width - (width - 60)) < 0.01 || (layout.cell == 14 && layout.width > width - 60))
                    }
                }
            }
        }
        #expect(abs(StepLayout(steps: 14, width: 345).cell - 285.0 / 14) < 0.001)  // 7/8 in 16ths
        #expect(StepLayout(steps: 24, width: 345).width == 336)  // 12/8 in 16ths scrolls
        #expect(StepLayout.height == 264)
    }

    @Test func marksAreTheSpecs() {
        let wide = StepLayout(steps: 8, width: 345), narrow = StepLayout(steps: 24, width: 345)
        #expect([.hard, .medium, .soft].map { wide.hit($0) } == [CGSize(width: 12, height: 32), CGSize(width: 12, height: 20), CGSize(width: 12, height: 9)])
        #expect([.hard, .medium, .soft].map { wide.hit($0, live: true) } == [CGSize(width: 18, height: 38), CGSize(width: 18, height: 26), CGSize(width: 18, height: 14)])
        #expect(abs(narrow.hit(.hard).width - 9.52) < 0.001 && narrow.hit(.hard, live: true).width == 12)
        #expect([StepLayout.dot(onBeat: true), StepLayout.dot(onBeat: false), StepLayout.dot(onBeat: false, live: true)] == [5, 3, 8])
    }

    /// The column playing differs in size, not only colour, at any width: its marks cover the
    /// ones under them and stay in their cell.
    @Test func whatPlaysIsBigger() {
        for steps in 1...48 {
            let layout = StepLayout(steps: steps, width: 327)
            for velocity in Groove.Velocity.allCases {
                let rest = layout.hit(velocity), live = layout.hit(velocity, live: true)
                #expect(live.width > rest.width + 1 && live.height >= rest.height + 5)
                #expect(live.width <= layout.cell && live.height <= StepLayout.rowHeight)
            }
        }
    }

    @Test func aPadHasThreeStrengths() {
        for height in [(StepLayout.height - PadGrid.gap) / 2, (PadGrid.leastHeight - PadGrid.gap) / 2] {
            #expect(PadGrid.velocity(at: -4, height: height) == .hard)
            #expect(PadGrid.velocity(at: 0, height: height) == .hard)
            #expect(PadGrid.velocity(at: height / 3 - 0.1, height: height) == .hard)
            #expect(PadGrid.velocity(at: height / 3 + 0.1, height: height) == .medium)
            #expect(PadGrid.velocity(at: height * 2 / 3 - 0.1, height: height) == .medium)
            #expect(PadGrid.velocity(at: height * 2 / 3 + 0.1, height: height) == .soft)
            #expect(PadGrid.velocity(at: height + 4, height: height) == .soft)
            // A thumb can still tell the thirds apart.
            #expect(height / 3 >= 32)
        }
    }

    /// Every built-in sound's name is whole beside the steps and on a pad, at the default text
    /// size and at the largest these rows use.
    @Test func namesStayWhole() {
        func width(_ name: String, _ size: CGFloat, _ style: UIFont.TextStyle, _ category: UIContentSizeCategory) -> CGFloat {
            let base = UIFont(descriptor: UIFontDescriptor(fontAttributes: [.family: Theme.family, .traits: [UIFontDescriptor.TraitKey.weight: UIFont.Weight.semibold]]), size: size)
            let font = UIFontMetrics(forTextStyle: style).scaledFont(for: base, compatibleWith: UITraitCollection(preferredContentSizeCategory: category))
            return NSAttributedString(string: name, attributes: [.font: font]).size().width
        }
        let padWidth = (327 - 2 * PadGrid.gap) / 3
        for section in [SoundInfo.Section.kit, .percussion, .electronic, .click] {
            for sound in SoundCatalog.sounds(in: section) {
                for category in [UIContentSizeCategory.large, .extraExtraExtraLarge] {
                    let row = width(sound.shortName, 14, .footnote, category), pad = width(sound.shortName, 18, .headline, category)
                    #expect(row * StepLayout.nameScale <= StepLayout.nameWidth - 3, "\(sound.shortName) \(row) \(category.rawValue)")
                    #expect(pad * PadGrid.nameScale <= padWidth - 36, "\(sound.shortName) \(pad) \(category.rawValue)")
                }
            }
        }
    }
}
