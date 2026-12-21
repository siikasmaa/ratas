// The state of a ride, which is all the screen and the world read.
//
// The ride itself, a loop that takes sensor readings and presses in and gives
// this out, is not written yet. `DemoRide` stands in for it, so that the look
// can be built and checked first. Its numbers are the canvas's and decide nothing.

import Foundation

public struct RideState: Equatable, Sendable {
    /// Seconds ridden. The clock stops while the ride is paused.
    public var elapsed: Int
    /// Watts.
    public var power: Int
    /// Revolutions a minute.
    public var cadence: Int
    /// Beats a minute, when there is a strap.
    public var heartRate: Int?
    /// Kilometres an hour.
    public var speed: Double
    /// Metres ridden.
    public var distance: Double
    /// Kilojoules of work done.
    public var energy: Double
    /// The slope of the road, in per cent.
    public var grade: Double?
    public var paused: Bool
    /// The workout, when the ride has one.
    public var workout: Workout?
    /// The workout's intensity, in per cent.
    public var intensity: Int
    /// The rider's FTP in watts, which the zones are shares of.
    public var ftp: Int

    public init(
        elapsed: Int = 0, power: Int = 0, cadence: Int = 0, heartRate: Int? = nil, speed: Double = 0,
        distance: Double = 0, energy: Double = 0, grade: Double? = nil, paused: Bool = false,
        workout: Workout? = nil, intensity: Int = 100, ftp: Int = 250
    ) {
        self.elapsed = elapsed
        self.power = power
        self.cadence = cadence
        self.heartRate = heartRate
        self.speed = speed
        self.distance = distance
        self.energy = energy
        self.grade = grade
        self.paused = paused
        self.workout = workout
        self.intensity = intensity
        self.ftp = ftp
    }

    /// Where in the workout the ride is.
    public var place: WorkoutPlace? {
        workout?.place(at: elapsed)
    }

    /// The power to hold now.
    public var target: Int? {
        guard let workout, let place else { return nil }
        return workout.watts(of: place.index, intensity: intensity)
    }

    /// The zone the panels and the kerb are coloured by: the target's in a workout, and the power's without one.
    public var zone: PowerZone {
        PowerZone.of(watts: Double(target ?? power), ftp: Double(ftp))
    }

    /// The zone of the step after this one.
    public var nextZone: PowerZone? {
        guard let workout, let place, place.index + 1 < workout.steps.count else { return nil }
        return PowerZone.of(watts: Double(workout.watts(of: place.index + 1, intensity: intensity)), ftp: Double(ftp))
    }

    /// How long before a step ends its arch stands on the road. The iPad artboard's 20 seconds.
    public static let archLead = 20

    /// The nearest an arch is stood, in metres. A rider who is stopped or nearly so gets none yet.
    public static let archNearest = 20.0

    /// How far ahead the arch to the next step stands, in metres, once the step is nearly over.
    public var archAhead: Double? {
        guard !paused, let place, nextZone != nil, place.left <= RideState.archLead, place.left > 0 else { return nil }
        let ahead = Double(place.left) * speed / 3.6
        return ahead >= RideState.archNearest ? ahead : nil
    }
}

/// A ride with nobody on it, for looking at the screens. It rides the canvas's workout at the canvas's numbers.
public struct DemoRide: Sendable {
    public private(set) var state: RideState
    private var ticks = 0

    /// The workout on the canvas: three times ten minutes at threshold.
    public static let workout = Workout("Threshold 3 × 10", steps: [
        WorkoutStep("Warm-up", seconds: 600, watts: 150),
        WorkoutStep("Threshold", seconds: 600, watts: 240, counted: true),
        WorkoutStep("Recovery", seconds: 300, watts: 130),
        WorkoutStep("Threshold", seconds: 600, watts: 240, counted: true),
        WorkoutStep("Recovery", seconds: 300, watts: 130),
        WorkoutStep("Threshold", seconds: 600, watts: 240, counted: true),
        WorkoutStep("Cool-down", seconds: 600, watts: 120),
    ])

    /// - Parameter elapsed: Where in the workout to begin. The iPad artboard begins at 43:12.
    public init(elapsed: Int = 2592, distance: Double = 23_500, energy: Double = 0) {
        state = RideState(elapsed: elapsed, distance: distance, energy: energy, grade: 1.2, workout: DemoRide.workout)
        settle()
    }

    /// A second of riding.
    public mutating func tick() {
        guard !state.paused else { return }
        ticks += 1
        state.elapsed = min(state.elapsed + 1, max(0, (state.workout?.seconds ?? 1) - 1))
        settle()
        state.distance += state.speed / 3.6
        state.energy += Double(state.power) / 1000
    }

    public mutating func pause(_ paused: Bool) {
        state.paused = paused
        settle()
    }

    public mutating func changeIntensity(up: Bool) {
        state.intensity = Workout.intensity(state.intensity, pressed: up)
        settle()
    }

    /// Goes to the start of the next step. Does nothing on the last one.
    public mutating func skip() {
        guard let workout = state.workout, let place = state.place, place.index + 1 < workout.steps.count else { return }
        state.elapsed = place.end
        settle()
    }

    /// The speed the canvas gives a power.
    public static func speed(watts: Int) -> Double {
        36 * pow(Double(watts) / 240, 0.42)
    }

    /// A rider who holds the target, give or take a few watts.
    private mutating func settle() {
        guard !state.paused else {
            state.power = 0
            state.cadence = 0
            state.speed = 0
            return
        }
        let wobble = [3, 1, -2, 4, 0, 5, -3, 2][ticks % 8]
        let target = state.target ?? 0
        state.power = target + wobble
        state.cadence = 91 + (wobble > 2 ? 1 : 0)
        state.heartRate = 163 + (ticks % 5 > 2 ? 1 : 0)
        state.speed = DemoRide.speed(watts: target) + Double(wobble) * 0.07
    }
}
