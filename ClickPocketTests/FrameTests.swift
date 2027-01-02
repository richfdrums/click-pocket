import CoreGraphics
import Testing
@testable import ClickPocket

struct FrameTests {
    /// What the header, preset row and sentence leave for the middle.
    private func middle(_ height: CGFloat) -> CGFloat {
        let m = FrameMetrics(height: height)
        return height - 2 * FrameMetrics.rowHeight - (m.compact ? 48 : 60) - m.transportHeight
    }

    @Test func theMiddleTakesTheRoomLeft() {
        #expect(middle(759) == 345)  // 393x852
        #expect(middle(647) == 337)  // 375x667
    }

    @Test func theGapsGiveWayBeforeThePattern() {
        // The bottom goes first, then the gap above the transport, then the one above the tempo.
        let m = FrameMetrics(height: 740)
        #expect([m.bottomInset, m.lowerGap, m.upperGap] == [0, 24, 15])
        let least = FrameMetrics(height: 725)
        #expect(!least.compact)
        #expect([least.bottomInset, least.lowerGap, least.upperGap] == [0, 16, 8])
        for height in stride(from: CGFloat(725), through: 754, by: 1) { #expect(middle(height) == 340) }
    }

    @Test func whenItScrolls() {
        #expect(FrameMetrics(height: 724).compact)
        #expect(!FrameMetrics(height: 644).scrolls)
        #expect(FrameMetrics(height: 643).scrolls)
        #expect(FrameMetrics(height: 759, largeText: true).scrolls)
    }
}
