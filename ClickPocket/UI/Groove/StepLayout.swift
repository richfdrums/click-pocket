import CoreGraphics

/// The sizes of the step grid: a column per step of one bar, filling the width beside the pads'
/// names, or scrolling sideways when they'd be too narrow.
struct StepLayout: Equatable {
    static let nameWidth: CGFloat = 60
    /// How far a name may shrink at the largest text, so that it stays whole.
    static let nameScale: CGFloat = 0.65
    static let rowHeight: CGFloat = 44
    static let leastCell: CGFloat = 14
    static let height = rowHeight * CGFloat(Groove.padCount)

    let steps: Int
    let cell: CGFloat

    /// `width` is the room for the names and the steps.
    init(steps: Int, width: CGFloat) {
        self.steps = steps
        cell = max(Self.leastCell, (width - Self.nameWidth) / CGFloat(steps))
    }

    var width: CGFloat { cell * CGFloat(steps) }

    /// A hit's mark: as tall as it's hard, and bigger while it plays.
    func hit(_ velocity: Groove.Velocity, live: Bool = false) -> CGSize {
        let height: CGFloat = switch velocity {
        case .hard: live ? 38 : 32
        case .medium: live ? 26 : 20
        case .soft: live ? 14 : 9
        }
        return CGSize(width: live ? min(18, cell - 2) : min(12, cell * 0.68), height: height)
    }

    /// An empty step's dot.
    static func dot(onBeat: Bool, live: Bool = false) -> CGFloat { live ? 8 : onBeat ? 5 : 3 }
}
