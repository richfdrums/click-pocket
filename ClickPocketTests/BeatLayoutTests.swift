import SwiftUI
import Testing
@testable import ClickPocket

struct BeatLayoutTests {
    /// Every meter with every grouping the app offers.
    static let all: [(meter: Meter, grouping: [Int])] = Meter.units.flatMap { unit in
        Meter.beatRange.flatMap { beats -> [(meter: Meter, grouping: [Int])] in
            let meter = Meter(beats, unit)
            return meter.isGrouped ? meter.groupings.map { (meter, $0) } : [(meter, [])]
        }
    }

    /// The room for the rows on each screen, with a sentence of two lines and of three.
    static let rooms: [CGSize] = [
        CGSize(width: 393, height: 301), CGSize(width: 393, height: 273),
        CGSize(width: 375, height: 293), CGSize(width: 375, height: 271),
    ]

    /// The layout with numbers too narrow to need any room of their own.
    private func layout(_ meter: Meter, _ grouping: [Int], subdivided: Bool, in room: CGSize) -> BeatLayout {
        BeatLayout(meter: meter, grouping: grouping, levels: BasicClick.defaultLevels(meter, grouping), subdivided: subdivided,
                   in: room) { _, _ in 0 }
    }

    private func rows(_ meter: Meter, _ grouping: [Int]? = nil) -> [Int] {
        BeatLayout.rows(meter: meter, grouping: grouping ?? meter.defaultGrouping).map { $0.reduce(0) { $0 + $1.count } }
    }

    @Test func upToEightTakeOneRow() {
        for unit in Meter.units {
            for beats in 1...8 { #expect(rows(Meter(beats, unit)) == [beats]) }
        }
        #expect(BeatLayout.rows(meter: Meter(3, 8), grouping: [3]) == [[0..<3]])
        #expect(BeatLayout.rows(meter: Meter(7, 8), grouping: [2, 2, 3]) == [[0..<2, 2..<4, 4..<7]])
        #expect(BeatLayout.rows(meter: Meter(3, 4), grouping: []) == [[0..<1, 1..<2, 2..<3]])
    }

    @Test func moreBreakAsInTheSpec() {
        let plain = [9: [5, 4], 10: [5, 5], 11: [6, 5], 12: [6, 6], 13: [7, 6], 14: [7, 7], 15: [8, 7], 16: [8, 8]]
        let grouped = [9: [6, 3], 10: [6, 4], 11: [6, 5], 12: [6, 6], 13: [6, 7], 14: [8, 6], 15: [6, 6, 3], 16: [8, 8]]
        for beats in 9...16 {
            for unit in [2, 4] { #expect(rows(Meter(beats, unit)) == plain[beats], "\(beats)/\(unit)") }
            for unit in [8, 16] { #expect(rows(Meter(beats, unit)) == grouped[beats], "\(beats)/\(unit)") }
        }
        #expect(rows(Meter(15, 8), [2, 2, 2, 2, 2, 2, 3]) == [8, 7])
        #expect(rows(Meter(9, 8), [2, 2, 2, 3]) == [4, 5])
    }

    @Test func rowsKeepEveryBeatAndNeverSplitAGroup() {
        for (meter, grouping) in Self.all {
            let rows = BeatLayout.rows(meter: meter, grouping: grouping)
            #expect(rows.flatMap { $0 }.flatMap { Array($0) } == Array(0..<meter.beats), "\(meter) \(grouping)")
            if meter.isGrouped { #expect(rows.flatMap { $0 }.map(\.count) == grouping, "\(meter) \(grouping)") }
            #expect(rows.allSatisfy { $0.reduce(0) { $0 + $1.count } <= 8 }, "\(meter) \(grouping)")
        }
    }

    @Test func everythingFitsAndCanBeTapped() {
        for (meter, grouping) in Self.all {
            for room in Self.rooms {
                for subdivided in [false, true] {
                    let at = layout(meter, grouping, subdivided: subdivided, in: room)
                    func need(_ ok: Bool, _ line: Int = #line) { ClickPocketTests.check(ok, "\(meter) \(grouping) \(room) \(subdivided)", line) }
                    need(at.cell >= 44 - 0.001)
                    need(at.rowHeight >= 44)
                    need((0...16).contains(at.gap))
                    for row in at.rows {
                        let beats = row.reduce(0) { $0 + $1.count }
                        let width = 2 * at.margin + CGFloat(beats) * at.cell + CGFloat(row.count - 1) * at.gap
                        need(width <= room.width + 0.001)
                    }
                    need(CGFloat(at.rows.count) * at.rowHeight <= room.height + 0.001)
                    // A lit accent and the beam stay inside their row.
                    need(at.highest >= 0)
                    need(at.beamTop + BeatLayout.beamHeight <= at.rowHeight)
                    // The number, the syllable and the beam are centred in the row together.
                    let above = at.baseline - 0.72 * at.accent, below = at.rowHeight - at.beamTop - BeatLayout.beamHeight
                    need(abs(above - below) < 0.01)
                    need(at.syllable.map { (16...24).contains($0) } ?? !subdivided)
                    need(at.margin >= 6)
                }
            }
        }
    }

    @Test func sizesAreTheSpecs() {
        let four = layout(Meter(4, 4), [], subdivided: true, in: Self.rooms[0])
        #expect(four.margin == 24 && four.gap == 16 && four.cell == 74.25 && four.rowHeight == 150)
        #expect(abs(four.accent - 89.1) < 0.01)
        let seven = layout(Meter(7, 8), [2, 2, 3], subdivided: true, in: Self.rooms[0])
        #expect(seven.margin == 14 && abs(seven.cell - 47.57) < 0.01 && seven.syllable == 16)
        let fifteen = layout(Meter(15, 8), [3, 3, 3, 3, 3], subdivided: true, in: Self.rooms[1])
        #expect(fifteen.rowHeight == 91 && abs(fifteen.accent - 43.87) < 0.01)
        let small = layout(Meter(15, 8), [3, 3, 3, 3, 3], subdivided: true, in: Self.rooms[3])
        #expect(abs(small.accent - 41.47) < 0.01)
        let twelve = layout(Meter(12, 8), [3, 3, 3, 3], subdivided: false, in: Self.rooms[0])
        #expect(abs(twelve.accent - 43.87) < 0.01)
        let one = layout(Meter(1, 4), [], subdivided: true, in: Self.rooms[0])
        #expect(one.accent == 93 && one.syllable == 24)
        let sixteen = layout(Meter(16, 4), [], subdivided: true, in: Self.rooms[2])
        #expect(sixteen.margin == 6 && abs(sixteen.cell - 44) < 0.01 && abs(sixteen.gap - 11.0 / 7) < 0.01)
        #expect(BeatLayout.litScale == 1.15)
        #expect(four.size(of: .normal) == four.accent * 0.74 && four.size(of: .ghost) == four.accent * 0.5)
        #expect(sixteen.size(of: .ghost) == sixteen.accent * 0.5 && small.size(of: .ghost) > 16)
        #expect(layout(Meter(4, 4), [], subdivided: false, in: Self.rooms[0]).syllable == nil)
    }

    @Test func aScrollingCountKeepsItsHeight() {
        #expect(BeatLayout.naturalHeight(meter: Meter(4, 4), grouping: []) == 150)
        #expect(BeatLayout.naturalHeight(meter: Meter(12, 8), grouping: [3, 3, 3, 3]) == 224)
        #expect(BeatLayout.naturalHeight(meter: Meter(15, 8), grouping: [3, 3, 3, 3, 3]) == 336)
    }
}

/// The count in every theme's typefaces, by the glyphs' own shapes.
@MainActor
struct BeatGlyphTests {
    private func inEveryTheme(_ check: (ThemeID) -> Void) {
        let before = Theme.id
        defer { Theme.current = Palette.of(before); Theme.id = before }
        for id in ThemeID.allCases {
            Theme.current = Palette.of(id)
            Theme.id = id
            check(id)
        }
    }

    private func layout(_ meter: Meter, _ grouping: [Int], _ levels: [BeatLevel], subdivided: Bool, in room: CGSize) -> BeatLayout {
        BeatLayout(meter: meter, grouping: grouping, levels: levels, subdivided: subdivided, in: room, width: BeatCount.width)
    }

    /// A lit cell drawn at 3 times its size: where its number, syllables and beam are, from the
    /// cell's own corner.
    private func draw(_ number: Int, _ level: BeatLevel, _ syllables: String, _ at: BeatLayout) -> (rows: [ClosedRange<CGFloat>], number: ClosedRange<CGFloat>) {
        let edge = 40.0, scale = 3.0
        let renderer = ImageRenderer(content: BeatCell(number: number, level: level, syllables: syllables, lit: true, layout: at).padding(edge))
        renderer.scale = scale
        let image = renderer.cgImage!
        let w = image.width, h = image.height
        var alpha = [UInt8](repeating: 0, count: w * h)
        alpha.withUnsafeMutableBytes { bytes in
            CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue)!
                .draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        func runs(_ inked: [Bool]) -> [ClosedRange<CGFloat>] {
            var runs: [ClosedRange<CGFloat>] = [], start: Int?
            for (i, on) in (inked + [false]).enumerated() {
                if on, start == nil { start = i }
                if !on, let from = start { runs.append(from.points...i.points); start = nil }
            }
            return runs
        }
        let rows = runs((0..<h).map { y in (0..<w).contains { alpha[y * w + $0] > 40 } })
        let top = Int((rows[0].lowerBound + edge) * scale), bottom = Int((rows[0].upperBound + edge) * scale)
        let columns = runs((0..<w).map { x in (top..<bottom).contains { alpha[$0 * w + x] > 40 } })
        return (rows, columns.first!.lowerBound...columns.last!.upperBound)
    }

    /// Lit numbers next to each other, as when one fades while the next plays, for 1 to 16 beats
    /// with every grouping, all at one level, and accented among ghosts.
    @Test func litNeighboursNeverTouch() {
        inEveryTheme { theme in
            // Where each number's ink is around the middle of its cell, at size 1.
            var ink: [BeatLevel: [ClosedRange<CGFloat>]] = [:]
            for level in [BeatLevel.accent, .normal, .ghost] {
                ink[level] = (1...16).map { number in
                    // A cell with all the room it wants, its number at 60 points or more.
                    let at = BeatLayout(meter: Meter(1, 4), grouping: [], levels: [level], subdivided: false,
                                        in: CGSize(width: 393, height: 301)) { _, _ in 0 }
                    let drawn = draw(number, level, "", at).number
                    let size = at.size(of: level) * 1.15
                    return ((drawn.lowerBound - at.cell / 2) / size)...((drawn.upperBound - at.cell / 2) / size)
                }
            }
            for (meter, grouping) in BeatLayoutTests.all {
                let some = (0..<meter.beats).map { $0 % 3 == 2 ? BeatLevel.ghost : .accent }
                for levels in [BeatLevel.accent, .normal, .ghost].map({ Array(repeating: $0, count: meter.beats) }) + [some] {
                    for room in BeatLayoutTests.rooms {
                        let at = layout(meter, grouping, levels, subdivided: true, in: room)
                        func need(_ ok: Bool, _ line: Int = #line) { ClickPocketTests.check(ok, "\(theme) \(meter) \(grouping) \(levels[0]) \(room)", line) }
                        func reach(_ pulse: Int) -> ClosedRange<CGFloat> {
                            let level = levels[pulse], size = at.size(of: level) * 1.15, ink = ink[level]![pulse]
                            return (ink.lowerBound * size)...(ink.upperBound * size)
                        }
                        for pulse in 0..<meter.beats {
                            let r = reach(pulse)
                            need(r.upperBound - r.lowerBound <= at.cell - 4 + 0.5)
                        }
                        for group in at.rows.flatMap({ $0 }) {
                            for pulse in group.dropLast() {
                                let between = at.cell + reach(pulse + 1).lowerBound - reach(pulse).upperBound
                                need(between >= 3)
                            }
                        }
                    }
                }
            }
        }
    }

    /// The width of a number shrinks the whole count, not just that beat, and only when it must.
    @Test func onlyWideNumbersShrinkTheCount() {
        inEveryTheme { theme in
            let room = BeatLayoutTests.rooms[0], meter = Meter(12, 8), threes = [3, 3, 3, 3]
            let plain = layout(meter, threes, BasicClick.defaultLevels(meter, threes), subdivided: false, in: room)
            #expect(abs(plain.accent - 43.87) < 0.01, "\(theme)")
            let all = layout(meter, threes, Array(repeating: .accent, count: 12), subdivided: false, in: room)
            #expect(all.accent <= plain.accent, "\(theme)")
            // As large as it can be: up to its own size, or the width of its widest.
            let widest = (1...12).map { BeatCount.width($0, .accent) }.max()! * all.accent * 1.15
            #expect(all.accent == plain.accent || abs(widest - (all.cell - 4)) < 0.01, "\(theme)")
        }
    }

    /// From the top: the number, its syllables, the beam, with clear space between them.
    @Test func partsNeverMeetVertically() {
        inEveryTheme { theme in
            // The most room, and the least.
            for room in [BeatLayoutTests.rooms[0], BeatLayoutTests.rooms[3]] {
                for (meter, grouping, syllables) in [(Meter(1, 4), [], "&"), (Meter(4, 4), [], "&"), (Meter(4, 4), [], "e & a"),
                                                     (Meter(7, 8), [2, 2, 3], "&"), (Meter(8, 4), [], "e & a"),
                                                     (Meter(12, 8), [3, 3, 3, 3], "&"), (Meter(15, 8), [3, 3, 3, 3, 3], "&"),
                                                     (Meter(16, 4), [], "e & a"), (Meter(16, 8), Array(repeating: 2, count: 8), "&")] {
                    for level in BeatLevel.allCases {
                        let at = layout(meter, grouping, Array(repeating: level, count: meter.beats), subdivided: true, in: room)
                        let what = Comment(rawValue: "\(theme) \(meter) \(level) \(syllables) \(room)")
                        let rows = draw(meter.beats, level, syllables, at).rows
                        guard rows.count == 3 else {
                            Issue.record("\(rows.count) parts apart, not 3: \(what)")
                            continue
                        }
                        #expect(rows[1].lowerBound - rows[0].upperBound >= 1, what)
                        #expect(rows[2].lowerBound - rows[1].upperBound >= 1, what)
                        #expect(rows[0].lowerBound >= 0 && rows[2].upperBound <= at.rowHeight + 0.34, what)
                    }
                }
            }
        }
    }
}

/// `#expect` for the loops over every meter: it writes what failed only when it does.
private func check(_ ok: Bool, _ what: @autoclosure () -> String, _ line: Int) {
    if !ok { Issue.record("line \(line): \(what())") }
}

private extension Int {
    /// A pixel of a drawn cell, in points from the cell's corner.
    var points: CGFloat { CGFloat(self) / 3 - 40 }
}
