// Shimano Di2 over Bluetooth LE. A port of src/di2.ts; the caveats there apply.

public enum Shimano {
    /// "Shimano Bicycle Information": what bike computers read.
    public static let informationService = "000018EF-5348-494D-414E-4F5F424C4500"
    public static let dflyChannels = "00002AC2-5348-494D-414E-4F5F424C4500"
}

public enum ChannelState: String, Codable, Sendable {
    case idle, released, short, long, double
}

public struct DflyFrame: Equatable, Codable, Sendable {
    public var counter: UInt8
    /// State of D-Fly channels 1 to 4, in order.
    public var channels: [ChannelState]
}

/// Decodes a D-Fly report: a counter followed by one byte per channel.
/// A high nibble of F means the channel has nothing to report, and the
/// bits 0x10, 0x20 and 0x40 mean a short, long and double press.
public func decodeDfly(_ bytes: some Collection<UInt8>) -> DflyFrame? {
    guard (2...9).contains(bytes.count), let counter = bytes.first else { return nil }
    let channels = bytes.dropFirst().map { value -> ChannelState in
        if value >> 4 == 0xF { return .idle }
        if value & 0x10 != 0 { return .short }
        if value & 0x20 != 0 { return .long }
        if value & 0x40 != 0 { return .double }
        return .released
    }
    return DflyFrame(counter: counter, channels: channels)
}
