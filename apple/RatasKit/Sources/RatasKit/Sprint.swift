// A sprint: a step ridden all out, with one number and a tower of blocks.
// Its sizes are the canvas's, from the Apple TV's sprint artboard, and what its panels say is
// worked out here from the sprint's state. The views only draw this.
// See "A sprint." under "On each screen" in docs/cycling-app.md.
//
// The sprint itself, which would count the seconds and keep today's best, is not written yet.
// `DemoSprint` stands in for it. Its numbers are the canvas's and decide nothing.

import Foundation

// MARK: - Colours

/// The colours of the sprint's panels. They lie over the dusk world, so their fill and their quiet
/// colour are the dusk ones in `LookColor`. The other two are the sprint's own.
public enum SprintColor {
    /// The fill of a panel, and how much of the panel is its fill.
    public static let panel = LookColor.duskPanel
    public static let panelOpacity = LookColor.panelOpacity
    /// Labels, units and the names of the marks.
    public static let quiet = LookColor.duskQuiet
    /// The words of the chip, on the red.
    public static let chipText = VoxelColor(0x1B0D14)
    /// White at this much is a block of the tower that is not lit. The gauge's is at 16%.
    public static let unlitOpacity = 0.14
}

// MARK: - Sizes

/// The sizes of the sprint, in points on its artboard. It is larger throughout than the workout ride.
public struct SprintSizes: Equatable, Sendable {
    /// The artboard these were read from.
    public var artboard: LookPoint
    /// From the sides of the screen, and from its top and bottom.
    public var margin: LookPoint

    /// The labels of all three panels, and the line beside the speed's.
    public var label: Double

    /// The power panel, which runs down the whole left side.
    public var powerWidth: Double
    public var powerPadding: LookPadding
    /// Between the label's row and the number.
    public var powerRowGap: Double
    public var chip: Double
    public var chipPadding: LookPoint
    public var power: LookType
    /// The W after the power, and the gap before it.
    public var powerUnit: Double
    public var powerUnitGap: Double

    /// The tower, which stands on the foot of the power panel.
    public var towerHeight: Double
    public var towerBlockWidth: Double
    /// Between two blocks.
    public var towerGap: Double
    /// The lighter top edge of a block.
    public var towerEdge: Double

    /// A mark's line, which starts at the tower's left edge and is wider than a block.
    public var markWidth: Double
    public var markThickness: Double
    /// Where a mark's label starts, from the tower's left edge.
    public var markLabelLeft: Double
    /// The watts of a mark and the name under them.
    public var markFigure: LookType
    public var markName: LookType
    /// How far under the lower edge of its line a label's own lower edge is, with nothing in its way.
    public var markLabelDrop: Double
    /// The least there is between two labels.
    public var markLabelGap: Double

    /// The panel at the top right: which sprint, and the seconds left.
    public var intervalWidth: Double
    public var intervalPadding: LookPadding
    public var intervalRowGap: Double
    public var timeLeft: LookType
    /// The words under the seconds.
    public var timeLeftLine: Double

    /// The panel at the bottom right.
    public var speedWidth: Double
    public var speedPadding: LookPadding
    public var speedRowGap: Double
    public var speed: LookType
    /// The km/h after the speed, and the gap before it.
    public var speedUnit: Double
    public var speedUnitGap: Double

    /// The Apple TV: the sprint artboard, 1920 by 1080. There is no other artboard of a sprint.
    public static let appleTV = SprintSizes(
        artboard: LookPoint(1920, 1080), margin: LookPoint(80, 60), label: 34,
        powerWidth: 480, powerPadding: LookPadding(top: 36, sides: 36, bottom: 36), powerRowGap: 26,
        chip: 28, chipPadding: LookPoint(16, 4),
        power: LookType(204, line: 166, tracking: -5), powerUnit: 48, powerUnitGap: 14,
        towerHeight: 600, towerBlockWidth: 200, towerGap: 6, towerEdge: 7,
        markWidth: 224, markThickness: 5, markLabelLeft: 236,
        markFigure: LookType(34, line: 42), markName: LookType(28, line: 42),
        markLabelDrop: 47, markLabelGap: 16,
        intervalWidth: 420, intervalPadding: LookPadding(top: 32, sides: 36, bottom: 36), intervalRowGap: 26,
        timeLeft: LookType(228, line: 166, tracking: -5), timeLeftLine: 30,
        speedWidth: 560, speedPadding: LookPadding(top: 32, sides: 36, bottom: 36), speedRowGap: 24,
        speed: LookType(186, line: 146, tracking: -4), speedUnit: 44, speedUnitGap: 16
    )

    /// The height of one block: the blocks share the tower's height, less the gaps between them.
    public var towerBlockHeight: Double {
        let blocks = Double(SprintTower.blocks)
        return (towerHeight - towerGap * (blocks - 1)) / blocks
    }

    /// The height of a label: the watts over the name.
    public var markLabelHeight: Double {
        (markFigure.line ?? markFigure.size) + (markName.line ?? markName.size)
    }
}

// MARK: - The marks on the tower

// What the canvas shows. The tower is 600 high for its 14 blocks of 50 W, so a mark's power is a
// share of 700 W and of the height. The canvas draws two marks: 641 W, with the lower edge of its
// line 547 above the tower's foot, and 560 W at 478. Both are a line 5 thick with its middle at
// the power's share of the height, 549.4 and 480, put on whole points. That is the rule here.
//
// The labels are placed by hand on the canvas. Each is two lines of 42, the watts over the name,
// and starts 12 to the right of its line. The label of 641 W has its lower edge at 500, which is
// 47 under the lower edge of its line. That puts the line between the two: the watts stand on it
// and the name is under it. The label of 560 W would lie over the first if it did the same. Its
// lower edge is at 400, which leaves 16 between the two labels, and its top is one point above
// the top of its own line.
//
// What had to be decided is the rule behind those two labels, and what the canvas does not draw:
// - A label stands 47 under its line when nothing is in its way.
// - Two labels are kept 16 apart. The higher one stays and the lower one moves down.
// - No label leaves the tower. One that would go under the foot stops there, and the one above
//   it moves up. One that would go over the top stops at the top.
// - A power over the tower's 700 W is marked at the top, and its line stays on the tower.

extension SprintTower {
    /// The power the whole tower stands for.
    public static var watts: Int {
        blocks * wattsPerBlock
    }

    /// How far up the tower a power is, as a share of its height. It stays on the tower.
    public static func share(watts: Int) -> Double {
        min(1, max(0, Double(watts) / Double(SprintTower.watts)))
    }
}

/// A mark on the tower: a white line across it at a power, with the watts and a name beside it.
public struct SprintMark: Equatable, Sendable {
    /// Where the middle of the line is, as a share of the tower's height from its foot.
    public var share: Double
    /// The watts, as "641 W".
    public var figure: String
    /// What the mark is, as "Today’s best".
    public var name: String

    public init(watts: Int, name: String) {
        share = SprintTower.share(watts: watts)
        figure = "\(watts) W"
        self.name = name
    }
}

/// Where a mark is drawn, in points up from the foot of the tower.
public struct SprintMarkPlace: Equatable, Sendable {
    /// The lower edge of the line.
    public var line: Double
    /// The lower edge of the label.
    public var label: Double

    public init(line: Double, label: Double) {
        self.line = line
        self.label = label
    }
}

extension SprintSizes {
    /// The lower edge of a mark's line, in points up from the foot of the tower.
    ///
    /// - Parameter share: Where the middle of the line is, as a share of the tower's height.
    public func markLine(share: Double) -> Double {
        let edge = (share * towerHeight - markThickness / 2).rounded()
        return min(towerHeight - markThickness, max(0, edge))
    }

    /// Where the marks and their labels are drawn, in the order the marks were given.
    public func places(of marks: [SprintMark]) -> [SprintMarkPlace] {
        let lines = marks.map { markLine(share: $0.share) }
        let highest = max(0, towerHeight - markLabelHeight)
        let apart = markLabelHeight + markLabelGap
        var labels = lines.map { min(highest, max(0, $0 - markLabelDrop)) }
        // From the highest line down. Of two lines at one height the first given counts as the higher.
        let down = marks.indices.sorted { lines[$0] != lines[$1] ? lines[$0] > lines[$1] : $0 < $1 }
        for (above, below) in zip(down, down.dropFirst()) {
            labels[below] = min(labels[below], labels[above] - apart)
        }
        // And back up from the foot, for those that were pushed under it.
        let up = Array(down.reversed())
        if let lowest = up.first {
            labels[lowest] = max(0, labels[lowest])
        }
        for (below, above) in zip(up, up.dropFirst()) {
            labels[above] = max(labels[above], labels[below] + apart)
        }
        return marks.indices.map { SprintMarkPlace(line: lines[$0], label: labels[$0]) }
    }
}

// MARK: - The state of a sprint

public struct SprintState: Equatable, Sendable {
    /// Which sprint of the ride this is, counted from 1, and how many the ride has.
    public var number: Int
    public var count: Int
    /// Seconds of the sprint still to ride. The clock stops while the ride is paused.
    public var left: Int
    /// Watts.
    public var power: Int
    /// Revolutions a minute. No panel shows it. The rider's legs turn at it.
    public var cadence: Int
    /// Kilometres an hour.
    public var speed: Double
    /// The speed when the sprint began.
    public var startSpeed: Double
    /// The most watts of a sprint today. There is none before the first.
    public var best: Int?
    /// The power to stay above.
    public var floor: Int?
    public var paused: Bool
    /// The zone of what is ridden after the sprint. On the canvas that is zone 1.
    public var next: PowerZone?

    public init(
        number: Int = 1, count: Int = 1, left: Int = 0, power: Int = 0, cadence: Int = 0, speed: Double = 0,
        startSpeed: Double = 0, best: Int? = nil, floor: Int? = nil, paused: Bool = false, next: PowerZone? = .one
    ) {
        self.number = number
        self.count = count
        self.left = left
        self.power = power
        self.cadence = cadence
        self.speed = speed
        self.startSpeed = startSpeed
        self.best = best
        self.floor = floor
        self.paused = paused
        self.next = next
    }

    /// The zone the chip and the kerb are coloured by.
    public var zone: PowerZone {
        .allOut
    }

    /// How far ahead the arch at the sprint's end stands, in metres. The rules are the workout ride's:
    /// not while paused, not earlier than `RideState.archLead` seconds before the end, and not nearer
    /// than `RideState.archNearest`. The canvas's arch is 145 m ahead, which is its 9 seconds at 58 km/h.
    public var archAhead: Double? {
        guard !paused, next != nil, left > 0, left <= RideState.archLead else { return nil }
        let ahead = Double(left) * speed / 3.6
        return ahead >= RideState.archNearest ? ahead : nil
    }
}

extension WorldRide {
    /// A sprint: the kerb is in the red of all out, and the arch stands where the sprint ends.
    public init(_ sprint: SprintState) {
        self.init(
            speed: sprint.paused ? 0 : sprint.speed, cadence: sprint.paused ? 0 : Double(sprint.cadence),
            zone: sprint.zone, nextZone: sprint.next, archAhead: sprint.archAhead, step: sprint.number)
    }
}

// MARK: - What the panels say

/// Everything the panels of a sprint say.
public struct SprintReadout: Equatable, Sendable {
    public var zone: PowerZone
    public var power: String
    /// How many blocks of the tower are lit.
    public var lit: Int
    /// The tower's blocks from the foot up, each with the colour it is lit in. One that is not lit has none.
    public var blocks: [Grade?]
    /// The marks on the tower: today's best, when there is one, and then the power to stay above.
    public var marks: [SprintMark]
    /// The tower in words, for someone who cannot see it.
    public var tower: String

    /// Which sprint this is, as "Sprint 4 of 6".
    public var title: String
    /// The seconds left, and the words under them.
    public var left: String
    public var leftLine: String

    public var speed: String
    /// How much the sprint has added to the speed, as "+21 this sprint". A paused sprint has none.
    public var gain: String?

    /// What the canvas does not draw and was decided here: one second is "second to go"; a paused
    /// sprint says "Paused" under its seconds and nothing beside its speed; speed that was lost
    /// reads with a minus.
    public init(_ sprint: SprintState) {
        zone = sprint.zone
        power = "\(sprint.power)"
        let lit = SprintTower.lit(watts: sprint.power)
        self.lit = lit
        blocks = (0..<SprintTower.blocks).map { $0 < lit ? SprintTower.grade(block: $0) : nil }

        marks = []
        tower = "Power tower, at \(sprint.power) of \(SprintTower.watts) watts"
        if let best = sprint.best {
            marks.append(SprintMark(watts: best, name: "Today’s best"))
            tower += ", best sprint today \(best) watts"
        }
        if let floor = sprint.floor {
            marks.append(SprintMark(watts: floor, name: "Stay above"))
        }

        title = "Sprint \(sprint.number) of \(sprint.count)"
        left = "\(max(0, sprint.left))"
        leftLine = sprint.paused ? "Paused" : sprint.left == 1 ? "second to go" : "seconds to go"

        speed = Readout.tenths(sprint.speed)
        if sprint.paused {
            gain = nil
        } else {
            let gained = Int((sprint.speed - sprint.startSpeed).rounded())
            gain = (gained < 0 ? "-" : "+") + "\(abs(gained)) this sprint"
        }
    }
}

// MARK: - The demo

/// A sprint with nobody on it, for looking at the screen. It rides the canvas's numbers: sprint 4
/// of 6 at about 612 W, with 9 seconds that count down and start over.
public struct DemoSprint: Sendable {
    public private(set) var state: SprintState
    private var ticks = 0

    /// The canvas's numbers.
    public static let power = 612
    public static let speed = 58.4
    public static let cadence = 118
    /// How long one time round is: the countdown from 9, and its second at 0.
    public static let seconds = 10
    /// How far along the loop of the world the canvas begins its sprint.
    public static let start = 205.0
    /// What the canvas adds to the power, a second at a time.
    static let wobble = [0, 9, -6, 14, 4, -11, 7, 2, -4]

    public init() {
        // The canvas says +21 beside a speed of 58.4, so the sprint began at 37.4.
        state = SprintState(number: 4, count: 6, startSpeed: 37.4, best: 641, floor: 560)
        settle()
    }

    /// A second of sprinting.
    public mutating func tick() {
        guard !state.paused else { return }
        ticks += 1
        settle()
    }

    public mutating func pause(_ paused: Bool) {
        state.paused = paused
        settle()
    }

    /// What the world needs. The demo rides the same sprint again and again, so each time round
    /// counts as a step of its own, and gets its arch.
    public var world: WorldRide {
        var world = WorldRide(state)
        world.step = ticks / DemoSprint.seconds
        return world
    }

    /// A rider who holds the canvas's power, give or take a few watts.
    private mutating func settle() {
        state.left = DemoSprint.seconds - 1 - ticks % DemoSprint.seconds
        guard !state.paused else {
            state.power = 0
            state.cadence = 0
            state.speed = 0
            return
        }
        let wobble = DemoSprint.wobble[ticks % DemoSprint.wobble.count]
        state.power = DemoSprint.power + wobble
        state.cadence = DemoSprint.cadence
        state.speed = DemoSprint.speed + Double(wobble) * 0.04
    }
}
