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

    /// Where a view's ink is, across: runs of columns with any that `counts`, in points.
    @MainActor private func ink(_ view: some View, size: CGSize, counts: (_ r: Int, _ g: Int, _ b: Int) -> Bool) throws -> [ClosedRange<CGFloat>] {
        let scale: CGFloat = 3
        let host = UIHostingController(rootView: view.frame(width: size.width, height: size.height, alignment: .topLeading).background(.black).ignoresSafeArea())
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        defer { window.isHidden = true }
        window.rootViewController = host
        window.isHidden = false
        host.view.layoutIfNeeded()
        // A TimelineView draws a moment later.
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        let w = Int(size.width * scale), h = Int(size.height * scale)
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let context = try #require(CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in host.view.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true) }
        context.draw(try #require(image.cgImage), in: CGRect(x: 0, y: 0, width: w, height: h))
        var runs: [ClosedRange<CGFloat>] = []
        var start: Int?
        for x in 0...w {
            let on = x < w && (0..<h).contains { y in
                let i = (y * w + x) * 4
                return counts(Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]))
            }
            if on, start == nil { start = x }
            if !on, let s = start { runs.append(CGFloat(s) / scale...CGFloat(x) / scale); start = nil }
        }
        return runs
    }

    /// The column drawn as playing covers its own step's cell, and no other.
    @MainActor @Test(arguments: [0, 1, 5, 13, 23]) func thePlayingColumnIsOnItsStep(_ step: Int) throws {
        var groove = Groove()
        groove.setMeter(Meter(12, 8))
        groove.setResolution(2)
        let layout = StepLayout(steps: groove.stepsPerBar, width: 345)
        let drawn = try ink(PlayingColumn(now: (0, step), groove: groove, layout: layout),
                            size: CGSize(width: layout.width, height: StepLayout.height)) { r, g, b in r + g + b > 30 }
        #expect(drawn.count == 1)
        let column = try #require(drawn.first)
        #expect(abs(column.lowerBound - CGFloat(step) * layout.cell) < 0.5)
        #expect(abs(column.upperBound - CGFloat(step + 1) * layout.cell) < 0.5)
    }

    /// Each beat's number over the grid is centred on its first step, both where every step has
    /// its count and where only the beats have room.
    @MainActor @Test(arguments: [(4, 4, 2), (4, 4, 4), (12, 8, 2), (16, 4, 4)]) func beatNumbersAreOverTheirFirstSteps(_ beats: Int, _ unit: Int, _ perBeat: Int) throws {
        var groove = Groove()
        groove.setMeter(Meter(beats, unit))
        groove.setResolution(perBeat)
        let layout = StepLayout(steps: groove.stepsPerBar, width: 345)
        // Taller than the row, which the safe area may push down.
        let row = CountRow(groove: groove, compact: false, overSteps: true).environment(AppModel())
        let marks = try ink(row, size: CGSize(width: layout.width, height: 200)) { r, g, b in r + g + b > 150 }.map { ($0.lowerBound + $0.upperBound) / 2 }
        for beat in 0..<min(beats, 9) {
            let centre = (CGFloat(beat * perBeat) + 0.5) * layout.cell
            let nearest = try #require(marks.min { abs($0 - centre) < abs($1 - centre) })
            // A digit's ink is a little off the middle of its width, a "1" most.
            #expect(abs(nearest - centre) < 2, "beat \(beat + 1) at \(nearest), its step at \(centre)")
        }
    }

    /// A struck pad's name reads all the way through its flash: 3 to 1 at least, as large text
    /// needs, in every theme.
    @Test(arguments: ThemeID.allCases) func aStruckPadsNameStaysReadable(_ id: ThemeID) {
        let palette = Palette.of(id)
        for pad in palette.pads {
            let turn = PadFace.turn(pad, ground: palette.wood, ivory: palette.ivory)
            let rest = palette.wood.mixed(with: pad, PadFace.bottom)
            for step in 0...100 {
                let flash = Double(step) / 100
                let under = PadFace.luminance(rest.mixed(with: pad, flash)) + 0.05
                let name = PadFace.luminance(flash > turn ? palette.wood : palette.ivory) + 0.05
                #expect(max(under, name) / min(under, name) >= 3, "\(id) at \(flash)")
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
