// A climb, where a rider is on it, and what the panels of the climb's screen say about it.
// The numbers are the canvas's, from its Apple TV mountain climb artboard.
// See "A climb." under "On each screen" in docs/cycling-app.md.
//
// There is no ride up a real climb yet. `DemoClimb` stands in for it, as `DemoRide` does for the
// workout ride, so that the screen can be built and checked first.

/// A climb as data: its name and how steep each of its kilometres is.
///
/// It is a whole number of kilometres long. A place on it is given in metres from its foot.
public struct Climb: Equatable, Sendable {
    public var name: String
    /// The gradient of each kilometre, in per cent, from the foot.
    public var gradients: [Double]

    public init(_ name: String, gradients: [Double]) {
        self.name = name
        self.gradients = gradients
    }

    /// The length of the road, in metres.
    public var length: Double {
        Double(gradients.count) * 1000
    }

    /// A place kept on the climb: no lower than the foot and no higher than the top.
    public func place(_ position: Double) -> Double {
        min(length, max(0, position))
    }

    /// The kilometre a place is in, counted from 0. The top is in the last one.
    public func kilometre(at position: Double) -> Int? {
        guard !gradients.isEmpty else { return nil }
        return min(gradients.count - 1, Int(place(position) / 1000))
    }

    /// The gradient at a place, in per cent, which is that of its kilometre.
    public func gradient(at position: Double) -> Double {
        kilometre(at: position).map { gradients[$0] } ?? 0
    }

    /// The metres of road from a place to the top.
    public func distanceLeft(from position: Double) -> Double {
        length - place(position)
    }

    /// The metres still to rise from a place to the top.
    public func heightLeft(from position: Double) -> Double {
        guard let now = kilometre(at: position) else { return 0 }
        let here = (Double(now + 1) * 1000 - place(position)) * gradients[now] / 100
        return gradients[(now + 1)...].reduce(here) { $0 + $1 * 10 }
    }

    /// The steepest kilometre after the one a place is in. There is none in the last kilometre.
    /// Of two as steep as each other it is the nearer.
    public func steepestAhead(from position: Double) -> ClimbSteepest? {
        guard let now = kilometre(at: position), now + 1 < gradients.count else { return nil }
        var steepest = now + 1
        for kilometre in (now + 2)..<max(now + 2, gradients.count) where gradients[kilometre] > gradients[steepest] {
            steepest = kilometre
        }
        let foot = Double(steepest) * 1000 - place(position)
        return ClimbSteepest(gradient: gradients[steepest], kilometre: steepest, foot: foot, end: foot + 1000)
    }

    /// The rate of climbing, in metres of height an hour, from a speed in km/h and a gradient in per cent.
    public static func climbingRate(speed: Double, gradient: Double) -> Double {
        speed * gradient * 10
    }

    /// The slowest speed a time is worked out from, in km/h. A rider who is stopped is given none.
    public static let slowest = 1.0

    /// The minutes a distance in metres takes at a speed in km/h, to the nearest one.
    public static func minutes(for metres: Double, speed: Double) -> Int? {
        guard speed >= slowest else { return nil }
        return Int((metres / 1000 / speed * 60).rounded())
    }
}

/// The steepest kilometre still ahead of a rider.
public struct ClimbSteepest: Equatable, Sendable {
    /// In per cent.
    public var gradient: Double
    /// Which kilometre it is, counted from 0.
    public var kilometre: Int
    /// The metres from the rider to where it begins, which is what the panel counts down.
    public var foot: Double
    /// The metres from the rider to where it ends.
    public var end: Double
}

/// One of the six columns of a kilometre in the climb's bar.
public struct ClimbColumn: Equatable, Sendable {
    /// How many blocks tall. The columns rise with the road.
    public var blocks: Int
    /// How steep its kilometre is.
    public var grade: Grade
    public var time: ProfileColumn.Time

    /// The colour it is drawn in. What has been ridden loses its colour, and the current column is white.
    public var color: VoxelColor {
        time == .toCome ? grade.color : LookColor.text
    }

    /// How much of the colour is drawn.
    public var opacity: Double {
        time == .ridden ? ClimbProfile.riddenOpacity : 1
    }
}

/// A kilometre of the climb in the bar: its gradient over its columns.
public struct ClimbKilometre: Equatable, Sendable {
    /// The gradient as the bar writes it, as "8.2%".
    public var figure: String
    public var grade: Grade
    /// Whether the whole of it has been ridden. The figure is then in the ridden colour.
    public var ridden: Bool
    public var columns: [ClimbColumn]

    /// The colour of the figure.
    public var ink: VoxelColor {
        ridden ? LookColor.ridden : LookColor.text
    }
}

/// How the bar draws a climb: six columns of blocks for each kilometre, rising with the road.
public enum ClimbProfile {
    /// The columns of a kilometre.
    public static let columns = 6
    /// White at this much is a column that has been ridden.
    public static let riddenOpacity = 0.3

    /// The canvas's rule for a column's height, in points on its artboard. A running height starts
    /// at 8 and rises by the kilometre's gradient times 0.21 at every column. A column is that
    /// height in whole blocks, to the nearest one, where a block with the gap over it is 8.
    public static let start = 8.0
    public static let rise = 0.21
    public static let pitch = 8.0

    /// How much the running height rises for each per cent of gradient at a column.
    ///
    /// The canvas shows one climb, which rises 586 m and ends 10 blocks high. Its rule is kept for
    /// every climb that fits the bar by it, so a low climb is drawn low and two climbs can be told
    /// apart by their height. A climb that would outgrow the bar is drawn to a smaller scale
    /// instead, at which its highest column is exactly the most blocks the bar holds. On the
    /// Apple TV that is any climb that rises more than about 700 m.
    public static func rise(of climb: Climb, most: Int) -> Double {
        var height = 0.0
        var highest = 0.0
        for gradient in climb.gradients {
            height += gradient
            highest = max(highest, height)
        }
        guard highest > 0 else { return rise }
        return min(rise, max(0, Double(most) * pitch - start) / (Double(columns) * highest))
    }

    /// The kilometres of a climb for a rider at a place on it.
    ///
    /// The column the rider is in is the current one, those before it are ridden, and a kilometre
    /// is ridden once the rider is past all of it. A column is never less than one block, so a
    /// kilometre that goes down still shows.
    ///
    /// - Parameter most: The most blocks a column can have.
    public static func kilometres(of climb: Climb, at position: Double, most: Int) -> [ClimbKilometre] {
        let most = max(1, most)
        let step = rise(of: climb, most: most)
        let now = min(climb.gradients.count * columns - 1, Int(climb.place(position) * Double(columns) / 1000))
        var up = start
        var kilometres: [ClimbKilometre] = []
        for (index, gradient) in climb.gradients.enumerated() {
            let grade = Grade.of(gradient: gradient)
            var drawn: [ClimbColumn] = []
            for column in 0..<columns {
                up += gradient * step
                let place = index * columns + column
                drawn.append(ClimbColumn(
                    blocks: min(most, max(1, Int((up / pitch).rounded()))), grade: grade,
                    time: place < now ? .ridden : place == now ? .now : .toCome))
            }
            kilometres.append(ClimbKilometre(
                figure: Readout.tenths(gradient) + "%", grade: grade, ridden: (index + 1) * columns <= now,
                columns: drawn))
        }
        return kilometres
    }
}

/// The sizes of the climb's screen, in points on its artboard.
public struct ClimbSizes: Equatable, Sendable {
    /// The workout ride's sizes, which the climb uses for everything that is not listed here.
    /// Heart rate and cadence have no unit under them on a climb.
    public var ride: RideSizes

    /// The gradient in its white panel, the % after it, and the gap before the %.
    public var gradient: LookType
    public var gradientUnit: Double
    public var gradientUnitGap: Double

    /// The bar along the bottom, and between its name and its profile.
    public var barHeight: Double
    public var barGap: Double
    /// The climb's name, the distance left and the height left, in a column this wide.
    /// Each line is 1.22 times as high as its type.
    public var nameWidth: Double
    public var name: LookType
    public var distance: LookType
    public var height: LookType
    public var nameRowGap: Double

    /// The space the kilometres stand in, and between two of them.
    public var profileHeight: Double
    public var kilometreGap: Double
    /// A kilometre's gradient, and the gap between it and its columns.
    public var figure: LookType
    public var figureGap: Double
    /// Between two columns of a kilometre.
    public var columnGap: Double
    /// A block of a column, with the gap over it.
    public var block: Double
    public var blockGap: Double
    /// The most blocks a column has, which is as many as fit under a figure.
    public var profileBlocks: Int

    /// How tall a column of some blocks is.
    public func columnHeight(blocks: Int) -> Double {
        max(0, Double(blocks) * (block + blockGap) - blockGap)
    }

    /// The Apple TV: the mountain climb artboard, 1920 by 1080.
    public static let appleTV: ClimbSizes = {
        var ride = RideSizes.appleTV
        ride.bodyUnit = nil
        return ClimbSizes(
            ride: ride,
            gradient: LookType(172, line: 124, tracking: -3), gradientUnit: 56, gradientUnitGap: 12,
            barHeight: 160, barGap: 44,
            nameWidth: 324, name: LookType(34, line: 41.48), distance: LookType(30, line: 36.6),
            height: LookType(28, line: 34.16), nameRowGap: 2,
            profileHeight: 132, kilometreGap: 5, figure: LookType(26, line: 30), figureGap: 6,
            columnGap: 4, block: 6, blockGap: 2, profileBlocks: 12
        )
    }()
}

/// Everything the climb's own panels say. The power and the body are the workout ride's.
public struct ClimbReadout: Equatable, Sendable {
    /// The gradient now, as "8.2". Its % is the panel's.
    public var gradient: String
    /// The steepest kilometre still ahead and how far off it begins, as "9.6% in 1.1 km".
    /// In the last kilometre there is none, and the line says so.
    public var ahead: String
    /// The rate of climbing under the speed, as "1,115 m/h vertical".
    public var climbing: String

    public var name: String
    /// The distance left, as "3.1 km to the top".
    public var toTheTop: String
    /// The height left with a time, as "237 m up, about 14 min".
    public var up: String
    public var kilometres: [ClimbKilometre]
    /// The profile in words, for a rider who has it read out.
    public var profile: String

    /// - Parameters:
    ///   - position: Metres from the foot of the climb.
    ///   - speed: In km/h. The time left and the rate of climbing are worked out from it.
    ///   - most: The most blocks a column of the profile can have.
    public init(_ climb: Climb, at position: Double, speed: Double, most: Int = ClimbSizes.appleTV.profileBlocks) {
        let now = climb.gradient(at: position)
        gradient = Readout.tenths(now)
        // The distance is to where the steepest kilometre begins. The canvas's own numbers do not
        // agree here: its rider is 3.1 km from the top of 8 and the sixth kilometre is the steepest,
        // which is 0.1 km off, and its line says 1.1 km. That is the distance to where it ends.
        ahead = climb.steepestAhead(from: position).map {
            Readout.tenths($0.gradient) + "% in " + Readout.tenths($0.foot / 1000) + " km"
        } ?? "Last kilometre"
        let rate = max(0, Climb.climbingRate(speed: speed, gradient: now))
        climbing = ClimbReadout.thousands(Int(rate.rounded())) + " m/h vertical"

        name = climb.name
        let left = climb.distanceLeft(from: position)
        toTheTop = Readout.tenths(left / 1000) + " km to the top"
        let height = ClimbReadout.thousands(Int(max(0, climb.heightLeft(from: position)).rounded())) + " m up"
        up = Climb.minutes(for: left, speed: speed).map { height + ", about \($0) min" } ?? height
        kilometres = ClimbProfile.kilometres(of: climb, at: position, most: most)
        profile = ClimbReadout.words(climb, at: position)
    }

    /// A whole number with a comma before every three figures, as 1,115.
    public static func thousands(_ value: Int) -> String {
        let figures = Array(String(value.magnitude))
        var text = value < 0 ? "-" : ""
        for (index, figure) in figures.enumerated() {
            if index > 0 && (figures.count - index) % 3 == 0 { text.append(",") }
            text.append(figure)
        }
        return text
    }

    /// A count as the canvas writes it in a sentence: in a word up to twenty, and in figures beyond.
    static func word(_ count: Int) -> String {
        let words = [
            "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
            "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty",
        ]
        return words.indices.contains(count - 1) ? words[count - 1] : "\(count)"
    }

    /// The profile as a sentence, and where the rider is on it, as the canvas words them.
    ///
    /// The canvas has the one sentence, for a rider near the end of a kilometre. The start and the
    /// middle are worded to match: a kilometre is split in three.
    static func words(_ climb: Climb, at position: Double) -> String {
        guard let now = climb.kilometre(at: position) else { return "Climb profile" }
        let figures = climb.gradients.map { "\(Int($0.rounded()))" }
        let list = figures.count > 1
            ? figures.dropLast().joined(separator: ", ") + " and " + figures[figures.count - 1]
            : figures[0]
        let within = climb.place(position) - Double(now) * 1000
        let part = within < 1000 / 3 ? "at the start of" : within < 2000 / 3 ? "in the middle of" : "near the end of"
        return "Climb profile by kilometre: \(list) percent. You are \(part) kilometre \(word(now + 1))."
    }
}

/// A climb with nobody on it, for looking at the screen. It rides the canvas's climb at the canvas's numbers.
public struct DemoClimb: Sendable {
    /// What the power and the body panels read, and what the world is moved by.
    public private(set) var state: RideState
    public private(set) var climb: Climb
    /// Metres from the foot of the climb.
    public private(set) var position: Double
    private var ticks = 0

    /// The climb on the canvas: 8 km that rise 586 m.
    public static let stonewallPass = Climb("Stonewall Pass", gradients: [5.1, 6.4, 7.8, 8.2, 8.2, 9.6, 7.3, 6.0])

    /// The canvas holds 270 W in zone 5, and its world has an arch 60 m ahead that leads to zone 1.
    /// So its climb is ridden as a workout, and a step is about to end. The canvas does not show
    /// the workout. This one is five minutes at 270 W and three at 130 W, six times.
    public static let workout = Workout("Stonewall Pass", steps: (0..<6).flatMap { _ in
        [
            WorkoutStep("Effort", seconds: 300, watts: 270, counted: true),
            WorkoutStep("Recovery", seconds: 180, watts: 130),
        ]
    })

    /// How far along the loop of the world the canvas begins its climb.
    public static let start = 100.0

    /// - Parameters:
    ///   - position: Where on the climb to begin. The canvas is near the end of kilometre five.
    ///   - elapsed: Where in the workout to begin. The canvas's arch is 60 m ahead, which at its
    ///     speed is 16 seconds before the third effort ends.
    public init(position: Double = 4900, elapsed: Int = 1244) {
        climb = DemoClimb.stonewallPass
        self.position = DemoClimb.stonewallPass.place(position)
        state = RideState(elapsed: elapsed, workout: DemoClimb.workout, ftp: 250)
        settle()
    }

    /// What the world needs of the ride: its speed and cadence, the zone for the kerb, and the
    /// arch to the next step with the zone it leads to.
    public var world: WorldRide {
        WorldRide(state)
    }

    /// A second of riding. The workout and the climb both begin again when they are over.
    public mutating func tick() {
        ticks += 1
        state.elapsed = (state.elapsed + 1) % max(1, state.workout?.seconds ?? 1)
        let ridden = state.speed / 3.6
        position += ridden
        if position >= climb.length { position = 0 }
        state.distance += ridden
        state.energy += Double(state.power) / 1000
        settle()
    }

    /// The speed a power gives on a gradient: the canvas's 13.6 km/h for 270 W up 8.2%.
    ///
    /// On a climb nearly all the power goes into height, so the speed is the power over the
    /// gradient. A kilometre flatter than 3% is ridden as if it were 3%.
    public static func speed(watts: Int, gradient: Double) -> Double {
        13.6 * (Double(watts) / 270) * (8.2 / max(3, gradient))
    }

    /// A rider who holds a little under the target, give or take a few watts.
    private mutating func settle() {
        let wobble = [0, 3, -2, 4, 1, -3][ticks % 6]
        let target = state.target ?? 0
        let gradient = climb.gradient(at: position)
        state.power = max(0, target - 2 + wobble)
        state.cadence = 72 + (wobble > 2 ? 1 : 0)
        state.heartRate = 171
        state.speed = DemoClimb.speed(watts: target, gradient: gradient) + Double(wobble) * 0.03
        state.grade = gradient
    }
}
