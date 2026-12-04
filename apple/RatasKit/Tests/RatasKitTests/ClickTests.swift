import Testing
@testable import RatasKit

@Test func repeatedReportsAreOnePress() {
    var tracker = ClickTracker(.right)
    #expect(tracker.changes(in: .buttons(held: [])).isEmpty)
    #expect(tracker.changes(in: .buttons(held: [.plus])) == [ClickChange(button: .plus, pressed: true)])
    #expect(tracker.changes(in: .buttons(held: [.plus])).isEmpty)
    #expect(tracker.changes(in: .idle).isEmpty)
    #expect(tracker.changes(in: .battery(percent: 80)).isEmpty)
    #expect(tracker.held == [.plus])
    #expect(tracker.changes(in: .buttons(held: [.b])) == [
        ClickChange(button: .b, pressed: true),
        ClickChange(button: .plus, pressed: false),
    ])
}

@Test func aPuckOnlySpeaksForItsOwnButtons() {
    var tracker = ClickTracker(.left)
    #expect(tracker.changes(in: .buttons(held: [.a, .plus])).isEmpty)
    #expect(tracker.changes(in: .buttons(held: [.a, .minus])) == [ClickChange(button: .minus, pressed: true)])
}

@Test func aDroppedPuckLetsGo() {
    var tracker = ClickTracker(.left)
    _ = tracker.changes(in: .buttons(held: [.up, .minus]))
    #expect(tracker.releaseAll() == [
        ClickChange(button: .up, pressed: false),
        ClickChange(button: .minus, pressed: false),
    ])
    #expect(tracker.releaseAll().isEmpty)
    #expect(tracker.changes(in: .buttons(held: [.minus])) == [ClickChange(button: .minus, pressed: true)])
}

@Test func everyButtonBelongsToOneSide() {
    #expect(Set(ClickSide.left.buttons).isDisjoint(with: ClickSide.right.buttons))
    #expect(Set(ClickSide.left.buttons + ClickSide.right.buttons) == Set(ClickButton.allCases))
}
