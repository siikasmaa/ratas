public enum Gesture: String, Codable, CaseIterable, Sendable {
    case short, long, double
}

public struct Press: Hashable, Codable, Sendable {
    /// D-Fly channel, 1 to 4.
    public var channel: Int
    public var gesture: Gesture

    public init(channel: Int, gesture: Gesture) {
        self.channel = channel
        self.gesture = gesture
    }
}

/// Turns the stream of D-Fly reports into presses.
///
/// A channel's byte is its state plus a count in the low nibble, so a press
/// is a byte that changed into a pressed state. This reading of the count is
/// a guess that has not been checked against a bike.
public struct DflyTracker: Sendable {
    private var previous: [UInt8]?

    public init() {}

    /// Forgets the last report, for when the bike reconnects.
    public mutating func reset() {
        previous = nil
    }

    public mutating func presses(in bytes: [UInt8]) -> [Press] {
        guard let frame = decodeDfly(bytes) else { return [] }
        defer { previous = bytes }
        // The first report may describe a press from before the connection.
        guard let previous else { return [] }
        return frame.channels.enumerated().compactMap { index, state in
            let at = index + 1
            guard at >= previous.count || previous[at] != bytes[at] else { return nil }
            let gesture: Gesture? = switch state {
            case .short: .short
            case .long: .long
            case .double: .double
            case .idle, .released: nil
            }
            return gesture.map { Press(channel: index + 1, gesture: $0) }
        }
    }
}

/// Which button each press sends to the trainer app.
public struct Mapping: Equatable, Codable, Sendable {
    public var actions: [Press: ObcButton]

    public init(actions: [Press: ObcButton]) {
        self.actions = actions
    }

    /// Channels 1 and 2 shift, whether tapped or held.
    public static let shifting = Mapping(actions: [
        Press(channel: 1, gesture: .short): .shiftUp,
        Press(channel: 1, gesture: .long): .shiftUp,
        Press(channel: 2, gesture: .short): .shiftDown,
        Press(channel: 2, gesture: .long): .shiftDown,
    ])
}

extension ObcButton {
    /// "uTurn" becomes "U turn".
    public var title: String {
        let spaced = name.reduce(into: "") { text, character in
            if character.isUppercase || (character.isNumber && text.last?.isNumber == false) { text.append(" ") }
            text.append(contentsOf: character.lowercased())
        }
        return spaced.prefix(1).uppercased() + spaced.dropFirst()
    }
}
