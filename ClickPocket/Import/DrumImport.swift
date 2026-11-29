import Foundation

/// Turns a Stem Studio song into a preset: the tempo and time signature, and when the song's
/// drums were transcribed, a groove made from one of its bars (or two in a row). The bars,
/// meter and feel are found as Stem Studio's own drum charts find them (drums.py: _bar_lines,
/// _quantize, _swing), so a bar here is the bar its chart shows.
struct DrumImport {
    /// One bar of the song.
    struct Bar: Identifiable {
        /// 0-based, in song order.
        let id: Int
        /// Where it starts: an index into the song's beats.
        let start: Int
        let beats: Int
        /// The section playing at its start ("Verse 2"), if the song has sections.
        let section: String?
        /// Its hits on the grid: (piece, step) → velocity, the loudest when two land together.
        let hits: [Key: Groove.Velocity]
        /// How many other bars are much like it (`alikeAt`).
        var alike = 0

        struct Key: Hashable, Comparable {
            let piece: StemStudioSong.Piece
            let step: Int
            static func < (a: Key, b: Key) -> Bool { (a.step, a.piece) < (b.step, b.piece) }
        }

        /// In the main meter, so it can be a groove.
        var usable = true
    }

    enum Feel: Equatable {
        case straight, swing8, swing16, triplet

        var label: String {
            switch self {
            case .straight: "Straight"
            case .swing8: "Swing / shuffle 8ths"
            case .swing16: "Swung 16ths"
            case .triplet: "Triplet feel"
            }
        }
    }

    let song: StemStudioSong
    let meter: Meter
    let bpm: Int
    let feel: Feel
    /// The groove's resolution, in steps per beat.
    let stepsPerPulse: Int
    /// Empty when the song has no drum transcription.
    let bars: [Bar]
    /// The bar picked to start with: the one most like the rest of the song (transcribed bars
    /// rarely repeat exactly, so the most typical one rather than the commonest).
    let suggested: Int?

    var hasDrums: Bool { !bars.isEmpty }

    init(_ song: StemStudioSong) {
        self.song = song
        let lines = Self.barLines(beats: song.beats.count, downbeats: song.downbeats)
        let beatsPerBar = lines.meter
        meter = Meter(beatsPerBar, 4)
        let tempo = song.bpm ?? Self.tempo(song.beats)
        bpm = min(max(Int(tempo.rounded()), AppModel.tempoRange.lowerBound), AppModel.tempoRange.upperBound)

        guard let hits = song.hits, !hits.isEmpty else {
            feel = .straight
            stepsPerPulse = 2
            bars = []
            suggested = nil
            return
        }

        // Each hit on a grid of 12 per beat (it holds 16ths and triplets), and the feel.
        let (placed, feel, steps) = Self.quantize(hits)
        self.feel = feel
        stepsPerPulse = steps

        // Bars: the tracked ones, plus whole bars of the main meter before the first, for hits
        // ahead of the beat map.
        var defs = lines.bars
        let firstHit = placed.map(\.beat).min() ?? 0
        while let first = defs.first, firstHit < first.start {
            defs.insert((first.start - beatsPerBar, beatsPerBar), at: 0)
        }
        let byBeat = Dictionary(grouping: placed, by: \.beat)
        let typical = Self.typicalLevels(hits)
        let sectionAt = Self.sectionFinder(song)

        var bars: [Bar] = []
        for (start, count) in defs {
            var cells: [Bar.Key: Groove.Velocity] = [:]
            for beat in start ..< start + count {
                for h in byBeat[beat] ?? [] {
                    let key = Bar.Key(piece: h.piece, step: (beat - start) * steps + h.slot)
                    let v = Self.velocity(h.db, typical: typical[h.piece] ?? 0)
                    if (cells[key]?.rawValue ?? 0) < v.rawValue { cells[key] = v }
                }
            }
            var bar = Bar(id: bars.count, start: start, beats: count, section: sectionAt(start), hits: cells)
            bar.usable = count == beatsPerBar
            bars.append(bar)
        }
        // Trim silent bars at either end.
        while bars.last?.hits.isEmpty == true { bars.removeLast() }
        let lead = bars.prefix { $0.hits.isEmpty }.count
        bars = Array(bars.dropFirst(lead)).enumerated().map { i, b in
            Bar(id: i, start: b.start, beats: b.beats, section: b.section, hits: b.hits, usable: b.usable)
        }

        // How alike the bars are: the share of their hits (piece and step, whatever the
        // velocity) they have in common. Suggest the bar most like the others.
        let sets = bars.map { Set($0.hits.keys) }
        var closeness = [Double](repeating: 0, count: bars.count)
        for i in bars.indices where bars[i].usable {
            for j in bars.indices where j != i && bars[j].usable {
                let sim = Self.similarity(sets[i], sets[j])
                closeness[i] += sim
                if sim >= Self.alikeAt { bars[i].alike += 1 }
            }
        }
        suggested = bars.filter { $0.usable && $0.hits.count >= 3 }.max { a, b in
            a.alike != b.alike ? a.alike < b.alike
                : closeness[a.id] != closeness[b.id] ? closeness[a.id] < closeness[b.id] : a.id > b.id
        }?.id ?? bars.first { $0.usable && !$0.hits.isEmpty }?.id
        self.bars = bars
    }

    /// Two bars are alike when they share this much of their hits.
    static let alikeAt = 0.75

    /// The hits two bars share, over the hits either has (1 for the same, 0 for nothing alike).
    static func similarity(_ a: Set<Bar.Key>, _ b: Set<Bar.Key>) -> Double {
        let union = a.union(b).count
        return union == 0 ? 1 : Double(a.intersection(b).count) / Double(union)
    }

    // MARK: The preset

    /// The preset: a groove from `bar` (and the next, for `twoBars`), else a plain click in
    /// the song's tempo and meter.
    func setup(bar: Int?, twoBars: Bool) -> Setup {
        var setup = Setup()
        setup.bpm = bpm
        setup.click.setMeter(meter)
        guard let bar, bars.indices.contains(bar) else { return setup }
        setup.mode = .groove
        setup.groove = groove(bar: bar, twoBars: twoBars)
        return setup
    }

    /// Whether `bar` can start a 2-bar groove: it and the next are both in the main meter.
    func canPair(_ bar: Int) -> Bool {
        bars.indices.contains(bar + 1) && bars[bar].usable && bars[bar + 1].usable
    }

    func groove(bar: Int, twoBars: Bool) -> Groove {
        let chosen = twoBars && canPair(bar) ? [bars[bar], bars[bar + 1]] : [bars[bar]]
        let perBar = meter.beats * stepsPerPulse

        // Pads: the pieces played, kit order, at most 6 (the least played go); then the
        // default percussion pads fill any left.
        var counts: [StemStudioSong.Piece: Int] = [:]
        for b in chosen { for key in b.hits.keys { counts[key.piece, default: 0] += 1 } }
        let pieces = counts.keys.sorted { counts[$0]! != counts[$1]! ? counts[$0]! > counts[$1]! : $0 < $1 }
            .prefix(Groove.padCount).sorted()
        var g = Groove()
        for pad in 0..<Groove.padCount { g.clear(pad: pad) }
        g.setMeter(meter)
        g.setBars(chosen.count)
        g.setResolution(stepsPerPulse)
        g.swing = feel == .swing8 || feel == .swing16 ? 2.0 / 3 : 0.5
        let fill = Groove().pads.filter { pad in !pieces.contains { $0.sound == pad.sound } }
        var padOf: [StemStudioSong.Piece: Int] = [:]
        for pad in 0..<Groove.padCount {
            if pad < pieces.count {
                g.pads[pad] = Groove.Pad(sound: pieces[pad].sound, volume: Self.volume(pieces[pad]))
                padOf[pieces[pad]] = pad
            } else {
                g.pads[pad] = fill[(pad - pieces.count) % fill.count]
            }
        }
        for (n, b) in chosen.enumerated() {
            for (key, v) in b.hits {
                guard let pad = padOf[key.piece], key.step < perBar else { continue }
                g.set(pad: pad, step: n * perBar + key.step, v)
            }
        }
        return g
    }

    private static func volume(_ piece: StemStudioSong.Piece) -> Double {
        switch piece {
        case .kick: 1
        case .snare: 0.9
        case .hatClosed, .ride: 0.7
        case .hatOpen, .crash: 0.6
        case .tomHigh, .tomMid, .tomFloor: 0.85
        }
    }

    // MARK: Bars (drums.py's _bar_lines)

    static let meters = [3, 4, 5, 6, 7]

    /// Every bar as (first beat, beats in it), and the commonest bar length. The tracker's
    /// downbeats are noisy (a whole section flagged every 2 beats, strays), so a Viterbi pass
    /// over (meter, place in bar) finds the cheapest consistent barring: a meter change has to
    /// be sustained to win.
    static func barLines(beats n: Int, downbeats: [Int]) -> (bars: [(start: Int, count: Int)], meter: Int) {
        guard n > 0 else { return ([], 4) }
        let missed = 0.3, stray = 0.5, odd = 3.0
        var isDown = [Bool](repeating: false, count: n)
        for d in downbeats where d < n { isDown[d] = true }
        let states = meters.flatMap { m in (0..<m).map { (m, $0) } }
        func index(_ m: Int, _ p: Int) -> Int { states.firstIndex { $0 == (m, p) }! }
        let prev = states.map { m, p in index(m, p > 0 ? p - 1 : m - 1) }

        func emit(_ i: Int) -> [Double] {
            states.map { _, p in p == 0 ? (isDown[i] ? -1 : missed) : (isDown[i] ? stray : 0) }
        }
        var cost = emit(0)
        var back = [[Int]](repeating: [Int](repeating: 0, count: states.count), count: n)
        for i in 1..<n {
            let bestPrev = cost.indices.min { cost[$0] < cost[$1] }!
            var next = [Double](repeating: .infinity, count: states.count)
            for k in states.indices {
                next[k] = cost[prev[k]]
                back[i][k] = prev[k]
                if states[k].1 == 0, cost[bestPrev] + odd < next[k] {  // an odd cut or meter change
                    next[k] = cost[bestPrev] + odd
                    back[i][k] = bestPrev
                }
            }
            let e = emit(i)
            cost = next.indices.map { next[$0] + e[$0] }
        }
        var k = cost.indices.min { cost[$0] < cost[$1] }!
        var path = [Int](repeating: 0, count: n)
        for i in stride(from: n - 1, through: 0, by: -1) {
            path[i] = k
            k = back[i][k]
        }
        var lines = (0..<n).filter { states[path[$0]].1 == 0 }
        if lines.first != 0 { lines.insert(0, at: 0) }  // a pickup
        let edges = lines + [n]
        var bars: [(start: Int, count: Int)] = []
        for (a, b) in zip(edges, edges.dropFirst()) {
            if b - a < 2, let last = bars.popLast() {  // a 1-beat bar is a meter change split: fold it in
                bars.append((last.start, last.count + b - a))
            } else {
                bars.append((a, b - a))
            }
        }
        var tally: [Int: Int] = [:]
        for b in bars { tally[b.count, default: 0] += 1 }
        let meter = tally.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }?.key ?? 4
        return (bars, meters.contains(meter) ? meter : 4)
    }

    // MARK: Grid and feel (drums.py's _quantize and _swing)

    struct Placed {
        let beat: Int
        /// The step within the beat, at the import's resolution.
        let slot: Int
        let piece: StemStudioSong.Piece
        let db: Double
    }

    /// Each hit on a beat and a step, and the song's feel and resolution. The feel comes from
    /// where the off-beat notes fall (plain 8ths fit every grid, so they'd outvote the e's and
    /// a's that tell straight from triplet). Triplet-feel songs then become swung 8ths or 16ths
    /// when the hits sit on a swing, and plain triplets otherwise. Straight songs use 8ths
    /// unless something lands on an e or an a.
    static func quantize(_ hits: [StemStudioSong.Hit]) -> ([Placed], Feel, Int) {
        let fr = hits.map { h -> Double in
            let x = h.beat + 1.0 / 24
            return x - x.rounded(.down) - 1.0 / 24
        }
        func near(_ ps: Double...) -> Int { fr.filter { f in ps.contains { abs(f - $0) < 1.0 / 24 } }.count }
        let triplet = Double(near(1.0 / 3, 2.0 / 3, 5.0 / 6)) > 1.5 * Double(near(0.25, 0.75))

        // On a grid of `g` per beat; a hit in the last 1/16 of a beat belongs to the next.
        func onGrid(_ g: Int) -> [(beat: Int, k: Int, hit: StemStudioSong.Hit)] {
            hits.map { h in
                var b = Int((h.beat + 1.0 / 16).rounded(.down))
                var k = Int(((h.beat - Double(b)) * Double(g)).rounded())
                if k >= g { b += 1; k = 0 }
                return (b, max(0, k), h)
            }
        }

        if !triplet {
            let grid = onGrid(4)
            let steps = grid.allSatisfy { $0.k % 2 == 0 } ? 2 : 4
            return (grid.map { Placed(beat: $0.beat, slot: $0.k / (4 / steps), piece: $0.hit.piece, db: $0.hit.db) }, .straight, steps)
        }
        // Sixths of a beat: 2 is the triplet's second note (or a swung 16th's e), 3 the &, 4
        // the third (a swung 8th's &), 5 a swung 16th's a.
        let grid = onGrid(6)
        let half = grid.filter { $0.k == 3 }.count, twoThirds = grid.filter { $0.k == 4 }.count
        let oneThird = grid.filter { $0.k == 2 }.count
        // Swung 8ths sit on the 1 and the third triplet; when the middle one is played as much,
        // it's triplets (drums.py keeps a beat's tuplets when two of its hits are off the swing).
        let feel: Feel = half > 2 * twoThirds ? .swing16
            : twoThirds > 2 * half && oneThird * 2 < twoThirds ? .swing8 : .triplet
        let table: [Int: Int]  // sixth → step at the new resolution
        let steps: Int
        switch feel {
        case .swing16: (table, steps) = ([0: 0, 2: 1, 3: 2, 5: 3], 4)
        case .swing8: (table, steps) = ([0: 0, 4: 1], 2)
        default: (table, steps) = ([0: 0, 2: 1, 4: 2], 3)
        }
        let placed = grid.map { g -> Placed in
            let nearest = table.keys.min { abs($0 - g.k) != abs($1 - g.k) ? abs($0 - g.k) < abs($1 - g.k) : $0 < $1 }!
            return Placed(beat: g.beat, slot: table[nearest]!, piece: g.hit.piece, db: g.hit.db)
        }
        return (placed, feel, steps)
    }

    // MARK: Helpers

    /// Each piece's usual full hit: the 80th percentile of its levels (not the median, which
    /// a part full of ghost notes pulls down).
    static func typicalLevels(_ hits: [StemStudioSong.Hit]) -> [StemStudioSong.Piece: Double] {
        Dictionary(grouping: hits, by: \.piece).mapValues { hs in
            let dbs = hs.map(\.db).sorted()
            return dbs[min(dbs.count - 1, dbs.count * 4 / 5)]
        }
    }

    /// A hit's level against its piece's usual full hit, as one of the 3 velocities: about as
    /// loud is hard, a little under medium, well under (a ghost note) soft.
    static func velocity(_ db: Double, typical: Double) -> Groove.Velocity {
        let rel = db - typical
        return rel >= -4 ? .hard : rel >= -11 ? .medium : .soft
    }

    /// The tempo from the beat map, when the song doesn't say: the median beat.
    static func tempo(_ beats: [Double]) -> Double {
        let gaps = zip(beats, beats.dropFirst()).map { $1 - $0 }.sorted()
        return gaps.isEmpty ? 120 : 60 / gaps[gaps.count / 2]
    }

    /// The section playing at a beat.
    private static func sectionFinder(_ song: StemStudioSong) -> (Int) -> String? {
        let beats = song.beats, sections = song.sections
        return { beat in
            guard !sections.isEmpty else { return nil }
            let t = beats[min(max(beat, 0), beats.count - 1)] + 0.05
            return sections.last { $0.start <= t }?.name ?? sections.first?.name
        }
    }
}
