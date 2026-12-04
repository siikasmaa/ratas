import Foundation
import Testing
@testable import RatasKit

// The fixtures are shared with test/fixtures.test.ts, so that the Swift and
// TypeScript decoders agree. They are read from the repository because a
// package cannot bundle files from outside its own directory.
private func fixture<T: Decodable>(_ name: String, file: String = #filePath) throws -> T {
    let root = URL(fileURLWithPath: file).appending(path: "../../../../..").standardized
    return try JSONDecoder().decode(T.self, from: Data(contentsOf: root.appending(path: "fixtures/\(name).json")))
}

private struct DflyCase: Decodable {
    var bytes: [UInt8]
    var frame: DflyFrame?
}

private struct ClickCase: Decodable {
    struct Report: Decodable {
        var type: String
        var held: [ClickButton]?
        var percent: Int?

        var report: ClickReport? {
            switch type {
            case "buttons": .buttons(held: held!)
            case "battery": .battery(percent: percent!)
            case "idle": .idle
            case "stopped": .stopped
            default: nil
            }
        }
    }

    var bytes: [UInt8]
    var report: Report?
}

private struct ObcFixtures: Decodable {
    struct State: Decodable {
        var button: ObcButton
        var state: UInt8

        init(from decoder: Decoder) throws {
            var pair = try decoder.unkeyedContainer()
            let name = try pair.decode(String.self)
            guard let button = ObcButton(name: name) else {
                throw DecodingError.dataCorruptedError(in: pair, debugDescription: "unknown button \(name)")
            }
            self.button = button
            state = try pair.decode(UInt8.self)
        }
    }

    struct Buttons: Decodable {
        var states: [State]
        var bytes: [UInt8]
    }

    struct Status: Decodable {
        var battery: Double?
        var ready: Bool
        var bytes: [UInt8]
    }

    struct Message: Decodable {
        var type: String
        var pattern, duration, intensity: UInt8?
        var appId, appVersion: String?
        var buttons, bytes: [UInt8]?

        var message: AppMessage? {
            switch type {
            case "keepAlive": .keepAlive
            case "haptic": .haptic(pattern: pattern!, duration: duration!, intensity: intensity!)
            case "appInfo": .appInfo(appId: appId!, appVersion: appVersion!, buttons: buttons!)
            case "unknown": .unknown(bytes: bytes!)
            default: nil
            }
        }
    }

    struct Read: Decodable {
        var bytes: [UInt8]
        var messages: [Message]
        var rest: [UInt8]
    }

    var buttons: [Buttons]
    var status: [Status]
    var read: [Read]
}

@Test func dflyFixtures() throws {
    let cases: [DflyCase] = try fixture("dfly")
    #expect(!cases.isEmpty)
    for c in cases { #expect(decodeDfly(c.bytes) == c.frame) }
}

@Test func clickFixtures() throws {
    let cases: [ClickCase] = try fixture("click")
    #expect(!cases.isEmpty)
    for c in cases {
        #expect((c.report == nil) == (c.report?.report == nil))
        #expect(decodeClick(c.bytes) == c.report?.report)
    }
}

@Test func openBikeControlFixtures() throws {
    let obc: ObcFixtures = try fixture("obc")
    #expect(!obc.buttons.isEmpty && !obc.status.isEmpty && !obc.read.isEmpty)
    for c in obc.buttons { #expect(encodeButtons(c.states.map { ($0.button, $0.state) }) == c.bytes) }
    for c in obc.status { #expect(encodeStatus(battery: c.battery, ready: c.ready) == c.bytes) }
    for c in obc.read {
        let read = readAppMessages(c.bytes)
        #expect(read.messages == c.messages.map(\.message))
        #expect(read.rest == c.rest)
    }
}

@Test func buttonNamesRoundTrip() {
    for button in ObcButton.allCases { #expect(ObcButton(name: button.name) == button) }
}
