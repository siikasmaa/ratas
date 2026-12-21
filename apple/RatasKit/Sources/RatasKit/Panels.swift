// What the panels of a ride say, worked out from the ride's state.
// The views only draw this. See "On each screen" in docs/cycling-app.md.

import Foundation

/// The gauge under the power: 20 blocks of 20 W, with a frame around the target.
public enum PowerGauge {
    public static let blocks = 20
    public static let wattsPerBlock = 20
    /// The frame's width in watts. Power inside it is on target.
    public static let frameWatts = 40

    /// How many blocks are lit.
    public static func lit(watts: Int) -> Int {
        min(blocks, max(0, Int((Double(watts) / Double(wattsPerBlock)).rounded())))
    }

    /// Where the frame starts and how wide it is, as shares of the gauge's width. It stays on the gauge.
    public static func frame(target: Int) -> (start: Double, width: Double) {
        let whole = Double(blocks * wattsPerBlock)
        let width = Double(frameWatts) / whole
        let start = Double(target) / whole - width / 2
        return (min(1 - width, max(0, start)), width)
    }
}

/// The line beside the target.
public enum Cue: Equatable, Sendable {
    case onTarget, below, above, paused

    public static func of(power: Int, target: Int, paused: Bool) -> Cue {
        if paused { return .paused }
        let half = PowerGauge.frameWatts / 2
        if power < target - half { return .below }
        if power > target + half { return .above }
        return .onTarget
    }

    /// The canvas draws *On target* and *Paused*. The other two are not drawn yet, and are one word
    /// because *Below target* does not fit beside the target on the Apple TV.
    public var text: String {
        switch self {
        case .onTarget: "On target"
        case .below: "Below"
        case .above: "Above"
        case .paused: "Paused"
        }
    }
}

/// A minute of the workout, as a column of blocks in the bar along the bottom.
public struct ProfileColumn: Equatable, Sendable {
    public enum Time: Equatable, Sendable {
        case ridden, now, toCome
    }

    /// How many blocks tall. A harder minute is taller.
    public var blocks: Int
    public var zone: PowerZone
    public var time: Time

    /// A column for every minute of a workout.
    ///
    /// The canvas shows heights only for its own workout: 3 blocks for recovery beside 8 for threshold, or
    /// 7 on the iPad. This rule gives those: the share of the hardest step's power, raised to one and a half.
    ///
    /// - Parameter most: The blocks of the hardest minute.
    public static func columns(of workout: Workout, elapsed: Int, intensity: Int, ftp: Int, most: Int) -> [ProfileColumn] {
        let peak = workout.steps.map(\.watts).max() ?? 0
        guard peak > 0 else { return [] }
        let minutes = (workout.seconds + 59) / 60
        let now = elapsed / 60
        return (0..<minutes).compactMap { minute in
            guard let place = workout.place(at: minute * 60) else { return nil }
            let watts = workout.steps[place.index].watts
            let share = pow(Double(watts) / Double(peak), 1.5)
            return ProfileColumn(
                blocks: max(1, Int((Double(most) * share).rounded())),
                zone: PowerZone.of(watts: Double(Workout.scaled(watts, intensity: intensity)), ftp: Double(ftp)),
                time: minute < now ? .ridden : minute == now ? .now : .toCome
            )
        }
    }
}

/// The tower of a sprint: 14 blocks of 50 W.
public enum SprintTower {
    public static let blocks = 14
    public static let wattsPerBlock = 50

    public static func lit(watts: Int) -> Int {
        min(blocks, max(0, Int((Double(watts) / Double(wattsPerBlock)).rounded())))
    }

    /// The colour of a block, counted from 0 at the bottom: green to 250 W, yellow to 400, orange to 550, red above.
    public static func grade(block: Int) -> Grade {
        if block > 10 { return .hardest }
        if block > 7 { return .hard }
        if block > 4 { return .medium }
        return .easy
    }
}

/// How the panels write their numbers.
public enum Readout {
    /// Minutes and seconds, as 5:07. The minutes run past 59.
    public static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return "\(s / 60):" + (s % 60 < 10 ? "0" : "") + "\(s % 60)"
    }

    /// One decimal, with a point.
    public static func tenths(_ value: Double) -> String {
        let tenths = Int((abs(value) * 10).rounded())
        return (value < 0 && tenths > 0 ? "-" : "") + "\(tenths / 10).\(tenths % 10)"
    }
}

/// Everything the panels of a workout ride say.
public struct WorkoutRideReadout: Equatable, Sendable {
    public var zone: PowerZone
    public var power: String
    public var lit: Int
    /// Nil outside a workout, where there is nothing to hold.
    public var target: Int?
    public var cue: Cue

    public var speed: String
    /// The grade under the speed, as "1.2% climb". The Apple TV has it.
    public var grade: String?

    public var step: String
    public var left: String
    /// What comes next, on one line: the iPad's has the power in it.
    public var next: String
    public var nextShort: String
    /// The next step's length and power, on the Apple TV's second line.
    public var nextInfo: String
    public var nextZone: PowerZone?

    public var heartRate: String
    public var cadence: String

    public var workout: String
    /// The time ridden of the whole, as "43:12 of 60:00".
    public var progress: String
    public var distance: String
    public var energy: String
    public var intensity: String

    public init(_ ride: RideState) {
        zone = ride.zone
        power = "\(ride.power)"
        lit = PowerGauge.lit(watts: ride.power)
        target = ride.target
        cue = Cue.of(power: ride.power, target: ride.target ?? ride.power, paused: ride.paused)

        speed = Readout.tenths(ride.speed)
        grade = ride.grade.map { g in
            Readout.tenths(abs(g)) + "% " + (g < -0.05 ? "descent" : g > 0.05 ? "climb" : "flat")
        }

        heartRate = ride.heartRate.map { "\($0)" } ?? "--"
        cadence = "\(ride.cadence)"
        distance = Readout.tenths(ride.distance / 1000) + " km"
        energy = "\(Int(ride.energy)) kJ"
        intensity = "\(ride.intensity)%"
        nextZone = ride.nextZone

        if let workout = ride.workout, let place = ride.place {
            step = workout.title(of: place.index)
            left = Readout.clock(place.left)
            self.workout = workout.name
            progress = Readout.clock(ride.elapsed) + " of " + Readout.clock(workout.seconds)
            if place.index + 1 < workout.steps.count {
                let after = workout.steps[place.index + 1]
                let watts = workout.watts(of: place.index + 1, intensity: ride.intensity)
                nextShort = "Next: \(after.name)"
                next = "Next: \(after.name), \(watts) W"
                nextInfo = Readout.clock(after.seconds) + " at \(watts) W"
            } else {
                nextShort = "Next: Finish"
                next = "Next: Finish"
                nextInfo = "Nice work"
            }
        } else {
            step = "Free ride"
            left = Readout.clock(ride.elapsed)
            self.workout = "Free ride"
            progress = Readout.clock(ride.elapsed)
            nextShort = ""
            next = ""
            nextInfo = ""
        }
    }
}
