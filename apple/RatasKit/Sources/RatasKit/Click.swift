// The Zwift Click over Bluetooth LE. A port of src/zwift.ts; the caveats there apply.

public enum Zwift {
    /// The service of the Click v2.
    public static let service = "FC82"
    /// Notifies the button and battery reports.
    public static let asyncReports = "00000002-19CA-4651-86E5-FA29DCDD09D1"
    /// Takes the greeting.
    public static let syncRx = "00000003-19CA-4651-86E5-FA29DCDD09D1"
    /// Indicates the answer to the greeting.
    public static let syncTx = "00000004-19CA-4651-86E5-FA29DCDD09D1"

    /// Company identifier 0x094A, as it appears at the start of manufacturer data. The byte after it is a `ClickSide.type`.
    public static let company: [UInt8] = [0x4A, 0x09]

    /// "RideOn" and two more bytes. A puck reports nothing until this is written to `syncRx`; sent without a key, the reports come unencrypted.
    public static let greeting: [UInt8] = [0x52, 0x69, 0x64, 0x65, 0x4F, 0x6E, 0x02, 0x03]
}

public enum ClickButton: String, Codable, CaseIterable, Sendable {
    case left, up, right, down, a, b, y, z, minus, plus

    /// The button's bit in a v2 report. A cleared bit is a held button.
    var bit: Int {
        switch self {
        case .left: 0x0001
        case .up: 0x0002
        case .right: 0x0004
        case .down: 0x0008
        case .a: 0x0010
        case .b: 0x0020
        case .y: 0x0040
        case .z: 0x0080
        case .minus: 0x0100
        case .plus: 0x1000
        }
    }
}

/// The two pucks of a Click v2. Each is a Bluetooth device of its own.
public enum ClickSide: String, CaseIterable, Sendable {
    case left, right

    /// The device type in the advertisement.
    public var type: UInt8 {
        switch self {
        case .left: 0x0B
        case .right: 0x0A
        }
    }

    public var buttons: [ClickButton] {
        switch self {
        case .left: [.left, .up, .right, .down, .minus]
        case .right: [.a, .b, .y, .z, .plus]
        }
    }
}

public enum ClickReport: Equatable, Sendable {
    /// Sent on every change and repeated while a button is held. In the order of `ClickButton.allCases`.
    case buttons(held: [ClickButton])
    case battery(percent: Int)
    /// Sent while nothing happens.
    case idle
    /// A locked puck has stopped reporting.
    case stopped
}

/// The varint fields of a protobuf message by field number, or nil when it is cut short. Fields of other kinds are skipped.
private func varintFields(_ bytes: some Collection<UInt8>) -> [Int: Int]? {
    var fields: [Int: Int] = [:]
    var rest = bytes[...]
    func varint() -> Int? {
        var value = 0
        for shift in stride(from: 0, to: 35, by: 7) {
            guard let byte = rest.popFirst() else { return nil }
            value += Int(byte & 0x7F) << shift
            if byte < 0x80 { return value }
        }
        return nil
    }
    while !rest.isEmpty {
        guard let key = varint() else { return nil }
        let skipped: Int
        switch key & 7 {
        case 0:
            guard let value = varint() else { return nil }
            fields[key >> 3] = value
            skipped = 0
        case 1: skipped = 8
        case 2:
            guard let length = varint() else { return nil }
            skipped = length
        case 5: skipped = 4
        default: return nil
        }
        guard skipped <= rest.count else { return nil }
        rest = rest.dropFirst(skipped)
    }
    return fields
}

/// Decodes a notification of `Zwift.asyncReports`: a type byte followed by a protobuf message.
/// Nil for anything else, such as the answer to the greeting.
public func decodeClick(_ bytes: some Collection<UInt8>) -> ClickReport? {
    guard let type = bytes.first else { return nil }
    let message = bytes.dropFirst()
    switch type {
    case 0x15:
        return .idle
    case 0xFF:
        return message.first == 0x05 ? .stopped : nil
    case 0x19:
        return varintFields(message)?[1].map { .battery(percent: $0) }
    case 0x23:
        guard let map = varintFields(message)?[1] else { return nil }
        return .buttons(held: ClickButton.allCases.filter { map & $0.bit == 0 })
    case 0x37:
        // The original Click: plus and minus as fields 1 and 2. Zero is held, and a field left out of a protobuf message reads as zero.
        guard let fields = varintFields(message) else { return nil }
        return .buttons(held: [(ClickButton.minus, 2), (.plus, 1)].filter { fields[$0.1, default: 0] == 0 }.map(\.0))
    default:
        return nil
    }
}

public struct ClickChange: Equatable, Sendable {
    public var button: ClickButton
    public var pressed: Bool

    public init(button: ClickButton, pressed: Bool) {
        self.button = button
        self.pressed = pressed
    }
}

/// Turns the repeated button reports of one puck into presses and releases.
public struct ClickTracker: Sendable {
    public private(set) var held: Set<ClickButton> = []
    private let buttons: [ClickButton]

    /// A puck's report has a bit for every button, and only its own are to be believed.
    public init(_ side: ClickSide) {
        buttons = side.buttons
    }

    public mutating func changes(in report: ClickReport) -> [ClickChange] {
        guard case .buttons(let now) = report else { return [] }
        return buttons.compactMap { button in
            let pressed = now.contains(button)
            guard held.contains(button) != pressed else { return nil }
            if pressed { held.insert(button) } else { held.remove(button) }
            return ClickChange(button: button, pressed: pressed)
        }
    }

    /// Lets go of what is held, for when the puck drops out or stops with a button down.
    public mutating func releaseAll() -> [ClickChange] {
        defer { held = [] }
        return buttons.filter(held.contains).map { ClickChange(button: $0, pressed: false) }
    }
}
