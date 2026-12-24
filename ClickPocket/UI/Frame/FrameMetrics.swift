import SwiftUI

/// The sizes of the frame around both modes, from the height inside the safe area: full size,
/// or compact on a small iPhone. The rows keep these heights and the middle takes the rest, so
/// the transport is in the same place in Click and Groove.
struct FrameMetrics: Equatable {
    /// Sizes for a small iPhone (375x667).
    let compact: Bool
    /// Whether everything above the tempo scrolls as one: the text is larger than the frame is
    /// made for, or the screen is too short for it.
    let scrolls: Bool
    /// Above the tempo, between it and the transport, and under the transport.
    private(set) var upperGap: CGFloat
    private(set) var lowerGap: CGFloat
    private(set) var bottomInset: CGFloat

    static let margin: CGFloat = 24
    static let maxWidth: CGFloat = 430
    static let rowHeight: CGFloat = 44

    /// The shortest full-size frame, with its gaps at their smallest, and the shortest with
    /// them at full size.
    private static let regularHeight: CGFloat = 725, roomyHeight: CGFloat = 754
    private static let compactHeight: CGFloat = 644

    init(height: CGFloat, largeText: Bool = false) {
        compact = height < Self.regularHeight
        scrolls = largeText || height < Self.compactHeight
        upperGap = compact ? 4 : 15
        lowerGap = compact ? 14 : 26
        bottomInset = compact ? 8 : 12
        guard !compact else { return }
        // A little short, the gaps give way: the bottom first, then the lower, then the upper.
        var short = max(0, Self.roomyHeight - height)
        func shrink(_ gap: inout CGFloat, to least: CGFloat) {
            let by = min(short, gap - least)
            gap -= by
            short -= by
        }
        shrink(&bottomInset, to: 0)
        shrink(&lowerGap, to: 16)
        shrink(&upperGap, to: 8)
    }

    var numeralSize: CGFloat { compact ? 76 : 112 }
    var numeralHeight: CGFloat { compact ? 60 : 96 }
    var unitGap: CGFloat { compact ? 0 : 4 }
    var unitHeight: CGFloat { compact ? 16 : 20 }
    var nudgeHeight: CGFloat { compact ? 64 : 72 }
    /// What the settings panel leaves above the tempo for the count row.
    var countRoom: CGFloat { compact ? 59 : 72 }
    var playSize: CGFloat { compact ? 72 : 93 }

    /// Everything from the upper gap down.
    var transportHeight: CGFloat {
        upperGap + numeralHeight + unitGap + unitHeight + lowerGap + playSize + bottomInset
    }
}
