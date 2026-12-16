// A smart trainer over Bluetooth LE, by the standard Fitness Machine Service and by Zwift's own protocol.
// A port of src/trainer.ts.
//
// Zwift's protocol is not published. The messages come from Makinolo's write-up and the projects built on it
// (qdomyos-zwift, incyclist). A trainer that has been greeted over it is said to stop answering FTMS,
// so a session uses one or the other.

/// What a trainer says about the ride. A trainer leaves out what it does not measure.
public struct TrainerReading: Equatable, Sendable, Codable {
    /// Watts.
    public var power: Int?
    /// Revolutions a minute.
    public var cadence: Double?
    /// Kilometres an hour, of the flywheel taken as a wheel.
    public var speed: Double?
    /// Beats a minute, when the trainer passes on a strap.
    public var heartRate: Int?

    public init(power: Int? = nil, cadence: Double? = nil, speed: Double? = nil, heartRate: Int? = nil) {
        self.power = power
        self.cadence = cadence
        self.speed = speed
        self.heartRate = heartRate
    }
}

public enum Ftms {
    public static let service = "1826"
    public static let indoorBikeData = "2AD2"
    /// Takes the commands and indicates the answer to each.
    public static let controlPoint = "2AD9"
    public static let status = "2ADA"

    /// Has to be accepted before any other command is.
    public static let requestControl: [UInt8] = [0x00]
    public static let start: [UInt8] = [0x07]

    /// ERG: the trainer holds this power whatever the cadence.
    public static func targetPower(_ watts: Int) -> [UInt8] {
        [0x05] + int16(watts)
    }

    /// - Parameters:
    ///   - grade: Percent.
    ///   - wind: Metres a second, headwind positive.
    ///   - rolling: The coefficient of rolling resistance.
    ///   - drag: The drag area times half the air density, in kg/m.
    public static func simulation(grade: Double, wind: Double = 0, rolling: Double = 0.004, drag: Double = 0.51) -> [UInt8] {
        [0x11] + int16(Int((wind * 1000).rounded())) + int16(Int((grade * 100).rounded()))
            + [UInt8(clamping: Int((rolling * 10000).rounded())), UInt8(clamping: Int((drag * 100).rounded()))]
    }

    public struct Response: Equatable, Sendable, Codable {
        /// The first byte of the command this answers.
        public var command: UInt8
        /// 1 is success. 5 is "control not permitted", which means `requestControl` was not sent or not accepted.
        public var result: UInt8
        public var succeeded: Bool { result == 1 }
    }

    public static func response(_ bytes: [UInt8]) -> Response? {
        guard bytes.count >= 3, bytes[0] == 0x80 else { return nil }
        return Response(command: bytes[1], result: bytes[2])
    }

    /// Decodes an Indoor Bike Data report.
    public static func reading(_ bytes: [UInt8]) -> TrainerReading? {
        guard bytes.count >= 2 else { return nil }
        let flags = Int(bytes[0]) | Int(bytes[1]) << 8
        var at = 2
        var reading = TrainerReading()

        func take(_ length: Int) -> Int? {
            guard at + length <= bytes.count else { return nil }
            defer { at += length }
            return (0..<length).reduce(0) { $0 | Int(bytes[at + $1]) << (8 * $1) }
        }

        // The first bit is the other way round: the speed is there when it is clear.
        if flags & 0x0001 == 0 {
            guard let speed = take(2) else { return nil }
            reading.speed = Double(speed) / 100
        }
        if flags & 0x0002 != 0, take(2) == nil { return nil }
        if flags & 0x0004 != 0 {
            guard let cadence = take(2) else { return nil }
            reading.cadence = Double(cadence) / 2
        }
        if flags & 0x0008 != 0, take(2) == nil { return nil }
        if flags & 0x0010 != 0, take(3) == nil { return nil }
        if flags & 0x0020 != 0, take(2) == nil { return nil }
        if flags & 0x0040 != 0 {
            guard let power = take(2) else { return nil }
            reading.power = Int(Int16(truncatingIfNeeded: power))
        }
        if flags & 0x0080 != 0, take(2) == nil { return nil }
        if flags & 0x0100 != 0, take(5) == nil { return nil }
        if flags & 0x0200 != 0 {
            guard let heartRate = take(1) else { return nil }
            reading.heartRate = heartRate
        }
        return reading
    }

    private static func int16(_ value: Int) -> [UInt8] {
        let clamped = UInt16(bitPattern: Int16(clamping: value))
        return [UInt8(clamped & 0xFF), UInt8(clamped >> 8)]
    }
}

public enum HeartRate {
    public static let service = "180D"
    public static let measurement = "2A37"

    public static func beats(_ bytes: [UInt8]) -> Int? {
        guard let flags = bytes.first else { return nil }
        if flags & 1 == 0 { return bytes.count >= 2 ? Int(bytes[1]) : nil }
        return bytes.count >= 3 ? Int(bytes[1]) | Int(bytes[2]) << 8 : nil
    }
}

/// Zwift's protocol on a trainer. It shares its characteristics with the Click: commands go to `Zwift.syncRx`,
/// the ride is notified on `Zwift.asyncReports` and answers are indicated on `Zwift.syncTx`.
public enum ZwiftTrainer {
    /// A trainer takes no commands until greeted. Sources disagree on whether bytes follow the word.
    public static let greeting = Array("RideOn".utf8)

    /// The trainer works out the real ratio from cadence and flywheel speed, and makes up the difference in resistance.
    public static func gearRatio(_ ratio: Double) -> [UInt8] {
        var physical = ProtoWriter()
        physical.varint(2, UInt64((ratio * 10000).rounded()))
        return command { $0.message(5, physical) }
    }

    /// - Parameter percent: The slope the trainer should simulate.
    public static func grade(_ percent: Double) -> [UInt8] {
        var simulation = ProtoWriter()
        simulation.signed(2, Int64((percent * 100).rounded()))
        return command { $0.message(4, simulation) }
    }

    public static func targetPower(_ watts: Int) -> [UInt8] {
        command { $0.varint(3, UInt64(max(0, watts))) }
    }

    /// Asks for the gear ratio in use. The answer starts with 0x3C.
    public static let askGearRatio: [UInt8] = [0x00, 0x08, 0x88, 0x04]

    public static func reading(_ bytes: [UInt8]) -> TrainerReading? {
        guard bytes.first == 0x03, let fields = protoVarints(bytes.dropFirst()) else { return nil }
        return TrainerReading(
            power: fields[1].map(Int.init(clamping:)),
            cadence: fields[2].map { Double($0) },
            speed: fields[3].map { Double($0) / 100 },
            heartRate: fields[4].map(Int.init(clamping:))
        )
    }

    private static func command(_ fill: (inout ProtoWriter) -> Void) -> [UInt8] {
        var writer = ProtoWriter()
        fill(&writer)
        return [0x04] + writer.bytes
    }
}
