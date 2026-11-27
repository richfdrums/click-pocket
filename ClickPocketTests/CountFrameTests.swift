import Testing
@testable import ClickPocket

struct CountFrameTests {
    @Test func countsFromOneAndFadesThroughTheBeat() {
        #expect(CountFrame.at(nil) == nil)
        #expect(CountFrame.at(-0.1) == nil)
        #expect(CountFrame.at(0) == CountFrame(label: "1", intensity: 1, downbeat: true))
        #expect(CountFrame.at(1.5) == CountFrame(label: "2", intensity: 0.25, downbeat: false))
    }

    @Test func eighthMetersCountEveryEighth() {
        #expect(CountFrame.at(6.2)?.label == "7")
    }
}
