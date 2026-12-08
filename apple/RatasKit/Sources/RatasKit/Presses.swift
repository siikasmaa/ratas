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
/// is a byte that changed into a pressed state. The bike reports only when
/// something happens: a tap is one report, and a hold is a long press
/// followed by a release.
public struct DflyTracker: Sendable {
    private var previous: [UInt8]?

    public init() {}

    public mutating func presses(in bytes: [UInt8]) -> [Press] {
        guard let frame = decodeDfly(bytes) else { return [] }
        defer { previous = bytes }
        // With nothing to compare the first report to, a press in it counts
        // only when no other channel could have caused the report.
        let alone = frame.channels.filter { $0 != .idle }.count == 1
        return frame.channels.enumerated().compactMap { index, state in
            let at = index + 1
            if let previous {
                guard at >= previous.count || previous[at] != bytes[at] else { return nil }
            } else if !alone {
                return nil
            }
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
