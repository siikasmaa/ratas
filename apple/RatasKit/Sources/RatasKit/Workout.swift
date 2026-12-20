// A workout: steps, each a length and a power to hold.
//
// This is only what the ride screen needs to be drawn. The format a workout
// is kept in is an open question in docs/cycling-app.md.

public struct WorkoutStep: Equatable, Sendable {
    public var name: String
    public var seconds: Int
    /// The power to hold, at an intensity of 100%.
    public var watts: Int
    /// Whether the step is one of several of its name that are counted, as in "Threshold 2 of 3".
    public var counted: Bool

    public init(_ name: String, seconds: Int, watts: Int, counted: Bool = false) {
        self.name = name
        self.seconds = seconds
        self.watts = watts
        self.counted = counted
    }
}

/// Where in a workout a moment is.
public struct WorkoutPlace: Equatable, Sendable {
    /// Which step.
    public var index: Int
    /// Seconds of the step still to ride.
    public var left: Int
    /// The moment the step ends, in seconds from the start of the workout.
    public var end: Int
}

public struct Workout: Equatable, Sendable {
    public var name: String
    public var steps: [WorkoutStep]

    public init(_ name: String, steps: [WorkoutStep]) {
        self.name = name
        self.steps = steps
    }

    /// The length of the whole workout.
    public var seconds: Int {
        steps.reduce(0) { $0 + $1.seconds }
    }

    /// The step a moment is in. After the end it is the last step, with nothing left.
    public func place(at second: Int) -> WorkoutPlace? {
        guard !steps.isEmpty else { return nil }
        var start = 0
        for (index, step) in steps.enumerated() {
            let end = start + step.seconds
            if second < end { return WorkoutPlace(index: index, left: end - max(second, start), end: end) }
            start = end
        }
        return WorkoutPlace(index: steps.count - 1, left: 0, end: start)
    }

    /// A step's name as the step panel says it: with its number among the steps of that name, when they are counted.
    public func title(of index: Int) -> String {
        let step = steps[index]
        guard step.counted else { return step.name }
        let same = steps.indices.filter { steps[$0].counted && steps[$0].name == step.name }
        guard same.count > 1, let number = same.firstIndex(of: index) else { return step.name }
        return "\(step.name) \(number + 1) of \(same.count)"
    }

    /// The power to hold in a step, at an intensity in per cent.
    public func watts(of index: Int, intensity: Int = 100) -> Int {
        Workout.scaled(steps[index].watts, intensity: intensity)
    }

    /// A power at an intensity in per cent, to the nearest watt.
    public static func scaled(_ watts: Int, intensity: Int) -> Int {
        Int((Double(watts) * Double(intensity) / 100).rounded())
    }

    /// The least and the most the intensity can be, and how much a press changes it.
    public static let intensities = 70...130
    public static let intensityStep = 5

    /// The intensity after a press of the plus or the minus.
    public static func intensity(_ intensity: Int, pressed up: Bool) -> Int {
        min(intensities.upperBound, max(intensities.lowerBound, intensity + (up ? intensityStep : -intensityStep)))
    }
}
