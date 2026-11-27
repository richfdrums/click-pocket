import Testing
@testable import ClickPocket

struct CountFrameTests {
    @Test func countsFromOneAndFadesThroughTheBeat() {
        #expect(CountFrame.at(nil) == nil)
        #expect(CountFrame.at((-0.1, false)) == nil)
        #expect(CountFrame.at((0, false)) == CountFrame(label: "1", intensity: 1, downbeat: true))
        #expect(CountFrame.at((1.5, false)) == CountFrame(label: "2", intensity: 0.25, downbeat: false))
    }

    @Test func eighthMetersCountEveryEighth() {
        #expect(CountFrame.at((6.2, false))?.label == "7")
    }

    @Test func darkThroughSilentBars() {
        #expect(CountFrame.at((0, true)) == nil)
    }
}
