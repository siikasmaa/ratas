import Foundation
import Testing
@testable import RatasKit

@Test func firstReportCountsWhenOneChannelIsActive() {
    var tracker = DflyTracker()
    #expect(tracker.presses(in: [0x22, 0xF0, 0x11, 0xF0, 0xF0]) == [Press(channel: 2, gesture: .short)])

    // Either channel may have caused this one, so neither is taken.
    var late = DflyTracker()
    #expect(late.presses(in: [0x25, 0x03, 0x11, 0xF0, 0xF0]).isEmpty)
    #expect(late.presses(in: [0x26, 0x03, 0x22, 0xF0, 0xF0]) == [Press(channel: 2, gesture: .long)])
}

// What a bike sent for a tap on channel 2, a tap and a hold on channel 1, and a hold on channel 2.
@Test func aCaptureFromABike() {
    var tracker = DflyTracker()
    let reports: [[UInt8]] = [
        [0x22, 0xF0, 0x11, 0xF0, 0xF0],
        [0x23, 0x11, 0x11, 0xF0, 0xF0],
        [0x24, 0x22, 0x11, 0xF0, 0xF0],
        [0x25, 0x03, 0x11, 0xF0, 0xF0],
        [0x26, 0x03, 0x22, 0xF0, 0xF0],
        [0x27, 0x03, 0x03, 0xF0, 0xF0],
    ]
    #expect(reports.flatMap { tracker.presses(in: $0) } == [
        Press(channel: 2, gesture: .short),
        Press(channel: 1, gesture: .short),
        Press(channel: 1, gesture: .long),
        Press(channel: 2, gesture: .long),
    ])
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

@Test func otherReportsAreNotPresses() {
    var tracker = DflyTracker()
    // The bike also sends two bytes on this characteristic, which are not channels.
    #expect(tracker.presses(in: [0x10, 0x04]).isEmpty)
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
