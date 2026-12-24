import CoreGraphics

/// Where the big count's beats go: which rows they take, and how large each part of one is.
/// Every size comes from the room there is, so 1 to 16 beats fit with cells wide enough to tap.
struct BeatLayout: Equatable {
    /// Each row's groups, as the pulses in them. In /2 and /4 every beat is a group of its own.
    let rows: [[Range<Int>]]
    /// Beside the rows. Many beats need some of it.
    let margin: CGFloat
    /// Between groups.
    let gap: CGFloat
    /// A beat's cell: all of it can be tapped.
    let cell: CGFloat
    let rowHeight: CGFloat
    /// The size of an accented beat's number. The others are parts of it: `size(of:)`.
    let accent: CGFloat
    /// The size of the "&" under a number, or nil with no subdivision.
    let syllable: CGFloat?
    /// The line the numbers stand on, from the top of the row.
    let baseline: CGFloat

    static let beamHeight: CGFloat = 6
    /// How much bigger the beat playing gets.
    static let litScale: CGFloat = 1.15
    /// A digit's height, as a part of its size.
    private static let digit: CGFloat = 0.72

    /// Of a two-digit number's size, between its digits: they sit a little closer.
    static let tracking: CGFloat = -0.03

    /// `size` is the room for the rows, without the tempo slider. `width` is how wide a number
    /// is at size 1 in the typeface of its level.
    init(meter: Meter, grouping: [Int], levels: [BeatLevel], subdivided: Bool, in size: CGSize,
         width numberWidth: (Int, BeatLevel) -> CGFloat) {
        rows = Self.rows(meter: meter, grouping: grouping)
        let longest = CGFloat(rows.map { $0.reduce(0) { $0 + $1.count } }.max() ?? 1)
        let gaps = CGFloat((rows.map(\.count).max() ?? 1) - 1)
        margin = longest >= 8 ? 6 : longest == 7 ? 14 : FrameMetrics.margin
        let width = max(0, size.width - 2 * margin)
        gap = gaps == 0 ? 0 : max(0, min(16, (width - 44 * longest) / gaps))
        cell = (width - gap * gaps) / longest
        rowHeight = min(max(0, size.height) / CGFloat(rows.count), Self.fullHeight(rows: rows.count))
        // Two digits need more of the width.
        var accent = min(96, cell * (meter.beats >= 10 ? 0.8 : 1.2), rowHeight * 0.62)
        // One beat fades while the next is lit, both enlarged: they still mustn't touch.
        for (pulse, level) in levels.enumerated() where level != .mute {
            let width = numberWidth(pulse + 1, level) * Self.litScale * Self.part(level)
            if width > 0 { accent = min(accent, (cell - 4) / width) }
        }
        self.accent = accent
        syllable = subdivided ? min(max(accent * 0.27, 16), 24) : nil
        // The number, its syllable and the beam are centred in the row as one.
        let below = Self.beamTop(syllable) + Self.beamHeight
        baseline = (rowHeight + Self.digit * accent - below) / 2
    }

    /// The size of a beat's number, or of the accent its mute bar is measured from.
    func size(of level: BeatLevel) -> CGFloat {
        let size = accent * Self.part(level)
        return level == .ghost ? max(16, size) : size
    }

    private static func part(_ level: BeatLevel) -> CGFloat {
        switch level {
        case .accent, .mute: 1
        case .normal: 0.74
        case .ghost: 0.5
        }
    }

    /// The beam's top, from the top of the row.
    var beamTop: CGFloat { baseline + Self.beamTop(syllable) }

    /// The top of a lit accent, the tallest thing in a row.
    var highest: CGFloat { baseline - Self.digit * accent * Self.litScale }

    /// The height the rows take where there's room.
    static func naturalHeight(meter: Meter, grouping: [Int]) -> CGFloat {
        let count = rows(meter: meter, grouping: grouping).count
        return CGFloat(count) * fullHeight(rows: count)
    }

    private static func fullHeight(rows: Int) -> CGFloat { rows == 1 ? 150 : 112 }

    /// Under the baseline.
    private static func beamTop(_ syllable: CGFloat?) -> CGFloat { syllable.map { 8 + 1.25 * $0 } ?? 12 }

    // MARK: Rows

    /// Up to 8 beats take one row. More break where a group starts: into as few rows of 8 or
    /// fewer as will do, then the most even, then with the longer first.
    static func rows(meter: Meter, grouping: [Int]) -> [[Range<Int>]] {
        let sizes = meter.isGrouped && !grouping.isEmpty ? grouping : Array(repeating: 1, count: meter.beats)
        var start = 0
        let groups = sizes.map { size in
            defer { start += size }
            return start..<(start + size)
        }
        // The fewest rows that will do: one is enough for 8 beats.
        for count in 1...groups.count {
            let best = breaks(groups[...], into: count).min { a, b in
                let a = a.map(beats), b = b.map(beats)
                let unevenA = a.max()! - a.min()!, unevenB = b.max()! - b.min()!
                if unevenA != unevenB { return unevenA < unevenB }
                return b.lexicographicallyPrecedes(a)
            }
            if let best { return best }
        }
        return [groups]
    }

    private static func beats(_ row: [Range<Int>]) -> Int { row.reduce(0) { $0 + $1.count } }

    /// Every way to break the groups into `count` rows of 8 beats or fewer.
    private static func breaks(_ groups: ArraySlice<Range<Int>>, into count: Int) -> [[[Range<Int>]]] {
        if count == 1 { return beats(Array(groups)) <= 8 ? [[Array(groups)]] : [] }
        guard groups.count >= count else { return [] }
        return (1...(groups.count - count + 1)).flatMap { first -> [[[Range<Int>]]] in
            let row = Array(groups.prefix(first))
            guard beats(row) <= 8 else { return [] }
            return breaks(groups.dropFirst(first), into: count - 1).map { [row] + $0 }
        }
    }
}
