// OpenBikeControl, the protocol MyWhoosh takes button presses over.
// A port of src/obc.ts.
// https://github.com/OpenBikeControl/openbikecontrol-protocol

public enum OpenBikeControl {
    public static let serviceType = "_openbikecontrol._tcp"
    /// Goes in the `service-uuids` TXT record.
    public static let serviceUUID = "d273f680-d548-419d-b9d1-fa0472345229"
}

public enum ObcButton: UInt8, CaseIterable, Codable, Sendable {
    case shiftUp = 0x01
    case shiftDown = 0x02
    case up = 0x10
    case down = 0x11
    case left = 0x12
    case right = 0x13
    case select = 0x14
    case back = 0x15
    case menu = 0x16
    case home = 0x17
    case steerLeft = 0x18
    case steerRight = 0x19
    case emote = 0x20
    case pushToTalk = 0x21
    case screenshot = 0x24
    case increaseDifficulty = 0x30
    case decreaseDifficulty = 0x31
    case skipInterval = 0x32
    case pause = 0x33
    case resume = 0x34
    case lap = 0x35
    case previousInterval = 0x36
    case uTurn = 0x37
    case changeMode = 0x38
    case takeBreak = 0x39
    case joinRider = 0x3A
    case changeRoute = 0x3B
    case cruiseControl = 0x3C
    case cameraView = 0x40
    case hudToggle = 0x44
    case mapToggle = 0x45
    case spectateRider = 0x46
    case powerUp1 = 0x50
    case powerUp2 = 0x51
    case powerUp3 = 0x52

    /// The name used in src/obc.ts and the fixtures.
    public var name: String { String(describing: self) }

    public init?(name: String) {
        guard let button = Self.allCases.first(where: { $0.name == name }) else { return nil }
        self = button
    }
}

/// A button state message. State 1 is pressed and 0 released; the analog buttons take 2 to 255.
public func encodeButtons(_ states: [(button: ObcButton, state: UInt8)]) -> [UInt8] {
    [0x01] + states.flatMap { [$0.button.rawValue, $0.state] }
}

/// A device status message. `battery` is a percentage, or nil when there is none to report.
public func encodeStatus(battery: Double?, ready: Bool) -> [UInt8] {
    [0x02, battery.map { UInt8(min(100, max(0, $0.rounded()))) } ?? 0xFF, ready ? 1 : 0]
}

public enum AppMessage: Equatable, Sendable {
    case keepAlive
    case haptic(pattern: UInt8, duration: UInt8, intensity: UInt8)
    /// An empty `buttons` means the app takes every button.
    case appInfo(appId: String, appVersion: String, buttons: [UInt8])
    case unknown(bytes: [UInt8])
}

/// Splits what the app has sent into messages. The stream has no framing, so
/// the lengths come from the message types. Bytes of a message that has not
/// fully arrived are returned in `rest`, to be put in front of the next read.
public func readAppMessages(_ bytes: some Collection<UInt8>) -> (messages: [AppMessage], rest: [UInt8]) {
    let data = Array(bytes)
    var messages: [AppMessage] = []
    var at = 0
    reading: while at < data.count {
        switch data[at] {
        case 0x00:
            // Not in the specification: MyWhoosh sends a lone zero every few seconds.
            messages.append(.keepAlive)
            at += 1
        case 0x03:
            guard at + 4 <= data.count else { break reading }
            messages.append(.haptic(pattern: data[at + 1], duration: data[at + 2], intensity: data[at + 3]))
            at += 4
        case 0x04:
            let idStart = at + 3
            guard idStart <= data.count else { break reading }
            let versionStart = idStart + Int(data[idStart - 1]) + 1
            guard versionStart <= data.count else { break reading }
            let buttonsStart = versionStart + Int(data[versionStart - 1]) + 1
            guard buttonsStart <= data.count else { break reading }
            let end = buttonsStart + Int(data[buttonsStart - 1])
            guard end <= data.count else { break reading }
            messages.append(.appInfo(
                appId: String(decoding: data[idStart..<versionStart - 1], as: UTF8.self),
                appVersion: String(decoding: data[versionStart..<buttonsStart - 1], as: UTF8.self),
                buttons: Array(data[buttonsStart..<end])
            ))
            at = end
        default:
            // Without a length there is no way to find the next message.
            messages.append(.unknown(bytes: Array(data[at...])))
            at = data.count
        }
    }
    return (messages, Array(data[at...]))
}
