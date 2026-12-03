import Foundation
import Testing
@testable import RatasKit

@Test func firstReportIsOnlyABaseline() {
    var tracker = DflyTracker()
    #expect(tracker.presses(in: [0x01, 0x10, 0xF0, 0xF0, 0xF0]).isEmpty)
    #expect(tracker.presses(in: [0x02, 0x11, 0xF0, 0xF0, 0xF0]) == [Press(channel: 1, gesture: .short)])
}

@Test func pressesComeFromChangedChannels() {
    var tracker = DflyTracker()
    _ = tracker.presses(in: [0x01, 0xF0, 0xF0, 0xF0, 0xF0])
    #expect(tracker.presses(in: [0x02, 0x10, 0xF0, 0xF0, 0xF0]) == [Press(channel: 1, gesture: .short)])
    // The same report again, and a release, are not presses.
    #expect(tracker.presses(in: [0x03, 0x10, 0xF0, 0xF0, 0xF0]).isEmpty)
    #expect(tracker.presses(in: [0x04, 0x00, 0xF0, 0xF0, 0xF0]).isEmpty)
    #expect(tracker.presses(in: [0x05, 0x00, 0x20, 0xF0, 0x40]) == [
        Press(channel: 2, gesture: .long),
        Press(channel: 4, gesture: .double),
    ])
}

@Test func aRepeatedPressCountsUp() {
    var tracker = DflyTracker()
    _ = tracker.presses(in: [0x01, 0x11, 0xF0])
    #expect(tracker.presses(in: [0x02, 0x12, 0xF0]) == [Press(channel: 1, gesture: .short)])
    #expect(tracker.presses(in: [0x03, 0x13, 0xF0]) == [Press(channel: 1, gesture: .short)])
}

@Test func resetStartsOver() {
    var tracker = DflyTracker()
    _ = tracker.presses(in: [0x01, 0xF0, 0xF0])
    tracker.reset()
    #expect(tracker.presses(in: [0x02, 0x10, 0xF0]).isEmpty)
    #expect(tracker.presses(in: [0xFF]).isEmpty)
}

@Test func mappingSurvivesCoding() throws {
    let data = try JSONEncoder().encode(Mapping.shifting)
    #expect(try JSONDecoder().decode(Mapping.self, from: data) == Mapping.shifting)
}

@Test func buttonTitles() {
    #expect(ObcButton.uTurn.title == "U turn")
    #expect(ObcButton.shiftUp.title == "Shift up")
    #expect(ObcButton.powerUp1.title == "Power up 1")
    #expect(ObcButton.menu.title == "Menu")
}
