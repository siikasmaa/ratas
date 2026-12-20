// The colours, the stepped corners and the sizes of the panels over the world.
// The numbers are the canvas's, as written in "The look" in docs/cycling-app.md.
// A change to the look is made on the canvas first, then there, then here.

/// The colours of the panels. Every other colour on a panel is a zone's.
public enum LookColor {
    /// Behind everything, the fill of a panel, and text on white.
    public static let ground = VoxelColor(0x0E1824)
    /// Numbers and words. Also the main button, the panel that leads, and the mark on now in a bar.
    public static let text = VoxelColor(0xFFFFFF)
    /// Labels, units and second lines.
    public static let quiet = VoxelColor(0xD3DEE8)
    /// The quiet colour on a white panel.
    public static let quietOnWhite = VoxelColor(0x43566A)
    /// A button that is not the main one.
    public static let button = VoxelColor(0x2B3D52)
    /// A ride that is not in focus.
    public static let card = VoxelColor(0x16263A)
    /// Lines between table rows.
    public static let rule = VoxelColor(0x34475C)
    /// The gradient figures of kilometres already climbed.
    public static let ridden = VoxelColor(0xA9B8C6)
    /// The fill of a panel over the dusk world, on the sprint artboard.
    public static let duskPanel = VoxelColor(0x141022)
    /// The quiet colour on a dusk panel.
    public static let duskQuiet = VoxelColor(0xDED6EA)
    /// The label over a pacer.
    public static let pacerLabel = VoxelColor(0x0F4F66)

    /// How much of a panel is its fill. The world shows through the rest.
    public static let panelOpacity = 0.9
    /// The same for the bar along the bottom of the climb and of the iPad ride.
    public static let barOpacity = 0.92
    /// White at this much is a block of the gauge that is not lit.
    public static let unlitOpacity = 0.16
    /// White at this much is the lighter top edge of a big block.
    public static let edgeOpacity = 0.28
    /// The same for the small square beside the next step.
    public static let swatchEdgeOpacity = 0.35
    /// Minutes of the workout still to come are drawn at this much.
    public static let toComeOpacity = 0.42
}

/// A point on a panel, from its top left corner.
public struct LookPoint: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }
}

/// How a shape's corners are cut. Nothing in the look is rounded.
public struct SteppedCorners: Equatable, Sendable {
    /// How many steps a corner has.
    public var steps: Int
    /// The width and the height of one step.
    public var step: Double

    public init(steps: Int, step: Double) {
        self.steps = steps
        self.step = step
    }

    /// A panel: two steps of 7.
    public static let panel = SteppedCorners(steps: 2, step: 7)
    /// A button or a chip: one step of 5.
    public static let chip = SteppedCorners(steps: 1, step: 5)

    /// The outline of a rectangle with its corners cut, clockwise from the left end of the top left corner.
    ///
    /// A rectangle too small for its corners gets smaller steps, so that the outline never crosses itself.
    public func outline(width: Double, height: Double) -> [LookPoint] {
        guard steps > 0, step > 0, width > 0, height > 0 else {
            return [LookPoint(0, 0), LookPoint(width, 0), LookPoint(width, height), LookPoint(0, height)]
        }
        let s = min(step, min(width, height) / Double(2 * steps))
        let n = steps
        // The top left corner, from its lowest point to its rightmost.
        var corner = [LookPoint(0, Double(n) * s)]
        for k in 1...n {
            corner.append(LookPoint(Double(k) * s, Double(n - k + 1) * s))
            corner.append(LookPoint(Double(k) * s, Double(n - k) * s))
        }
        let topRight = corner.reversed().map { LookPoint(width - $0.x, $0.y) }
        let bottomRight = corner.map { LookPoint(width - $0.x, height - $0.y) }
        let bottomLeft = corner.reversed().map { LookPoint($0.x, height - $0.y) }
        return corner + topRight + bottomRight + bottomLeft
    }
}

/// The size and the fit of a line of type.
public struct LookType: Equatable, Sendable {
    public var size: Double
    /// The height the line is given, which for the big numbers is less than the type's own.
    public var line: Double?
    /// Added between letters. The big numbers are set tight.
    public var tracking: Double

    public init(_ size: Double, line: Double? = nil, tracking: Double = 0) {
        self.size = size
        self.line = line
        self.tracking = tracking
    }
}

/// The padding of a panel.
public struct LookPadding: Equatable, Sendable {
    public var top: Double
    public var sides: Double
    public var bottom: Double

    public init(top: Double, sides: Double, bottom: Double) {
        self.top = top
        self.sides = sides
        self.bottom = bottom
    }
}

/// The sizes of the workout ride, in points on its artboard. The climb uses the same.
public struct RideSizes: Equatable, Sendable {
    /// The artboard these were read from.
    public var artboard: LookPoint
    /// From the sides of the screen, and from its top and bottom.
    public var margin: LookPoint
    public var panelWidth: Double
    /// Between two panels in a stack.
    public var panelGap: Double
    /// The first panel of a stack, and between its rows.
    public var leadPadding: LookPadding
    public var leadRowGap: Double
    /// The second panel of a stack, and between its rows.
    public var secondPadding: LookPadding
    public var secondRowGap: Double

    public var label: Double
    public var chip: Double
    public var chipPadding: LookPoint
    public var power: LookType
    /// The W after the power, and the gap before it.
    public var powerUnit: Double
    public var unitGap: Double
    public var timeLeft: LookType
    public var speed: LookType
    public var speedUnit: Double
    public var body: LookType
    /// Between the two numbers of the body panel.
    public var bodyGap: Double
    /// The bpm and rpm under the body's numbers. The iPad has none.
    public var bodyUnit: Double?
    public var secondLine: Double
    /// The next step's line, its square, and the gap between them.
    public var nextLine: Double
    public var nextSwatch: Double
    public var nextGap: Double
    /// The next step's length and power on a line of its own. The iPad has none.
    public var nextInfo: Double?

    public var gaugeBlock: Double
    public var gaugeGap: Double
    /// The lighter top edge of a gauge block.
    public var gaugeEdge: Double
    /// The white frame around the target, and how far it stands above and below the blocks.
    public var targetFrame: Double
    public var gaugeRise: Double

    /// The bar along the bottom.
    public var barPadding: LookPadding
    /// The fixed height of the bar. The iPad's grows with its rows.
    public var barHeight: Double?
    public var barRowGap: Double
    /// Between the parts of the workout's row.
    public var barGap: Double
    public var workoutName: Double
    public var workoutLine: Double
    public var workoutNameWidth: Double
    public var workoutFiguresWidth: Double
    /// The space the columns stand in.
    public var profileHeight: Double
    /// A block of a minute's column, with the gap over it.
    public var profileBlock: Double
    public var profileBlockGap: Double
    public var profileColumnGap: Double
    /// The most blocks a column has.
    public var profileBlocks: Int

    /// The Apple TV: the threshold interval artboard, 1920 by 1080.
    public static let appleTV = RideSizes(
        artboard: LookPoint(1920, 1080), margin: LookPoint(80, 60), panelWidth: 400, panelGap: 24,
        leadPadding: LookPadding(top: 28, sides: 32, bottom: 30), leadRowGap: 20,
        secondPadding: LookPadding(top: 26, sides: 32, bottom: 26), secondRowGap: 16,
        label: 30, chip: 26, chipPadding: LookPoint(16, 4),
        power: LookType(166, line: 124, tracking: -3), powerUnit: 44, unitGap: 14,
        timeLeft: LookType(160, line: 124, tracking: -3),
        speed: LookType(112, line: 82, tracking: -2), speedUnit: 34,
        body: LookType(92, line: 68), bodyGap: 20, bodyUnit: 28,
        secondLine: 30, nextLine: 30, nextSwatch: 24, nextGap: 16, nextInfo: 28,
        gaugeBlock: 34, gaugeGap: 4, gaugeEdge: 5, targetFrame: 4, gaugeRise: 12,
        barPadding: LookPadding(top: 0, sides: 32, bottom: 0), barHeight: 124, barRowGap: 0, barGap: 40,
        workoutName: 32, workoutLine: 28, workoutNameWidth: 290, workoutFiguresWidth: 360,
        profileHeight: 88, profileBlock: 9, profileBlockGap: 2, profileColumnGap: 4, profileBlocks: 8
    )

    /// The iPad: the ride with touch controls, 1366 by 1024.
    public static let iPad = RideSizes(
        artboard: LookPoint(1366, 1024), margin: LookPoint(32, 32), panelWidth: 296, panelGap: 16,
        leadPadding: LookPadding(top: 20, sides: 24, bottom: 22), leadRowGap: 14,
        secondPadding: LookPadding(top: 18, sides: 24, bottom: 20), secondRowGap: 12,
        label: 20, chip: 18, chipPadding: LookPoint(12, 3),
        power: LookType(124, line: 90, tracking: -2), powerUnit: 30, unitGap: 10,
        timeLeft: LookType(112, line: 90, tracking: -2),
        speed: LookType(80, line: 58, tracking: -1), speedUnit: 24,
        body: LookType(66, line: 50), bodyGap: 16, bodyUnit: nil,
        secondLine: 20, nextLine: 19, nextSwatch: 16, nextGap: 9, nextInfo: nil,
        gaugeBlock: 24, gaugeGap: 3, gaugeEdge: 4, targetFrame: 3, gaugeRise: 9,
        barPadding: LookPadding(top: 20, sides: 24, bottom: 22), barHeight: nil, barRowGap: 18, barGap: 32,
        workoutName: 24, workoutLine: 20, workoutNameWidth: 220, workoutFiguresWidth: 120,
        profileHeight: 70, profileBlock: 8, profileBlockGap: 2, profileColumnGap: 3, profileBlocks: 7
    )
}

/// The sizes of the iPad's row of buttons and of the notice over a paused ride.
public enum TouchSizes {
    public static let buttonHeight = 64.0
    public static let buttonGap = 12.0
    /// The minus and the plus.
    public static let stepButtonWidth = 68.0
    /// The white one.
    public static let mainButtonWidth = 168.0
    public static let buttonPadding = 26.0
    public static let buttonText = 22.0
    public static let mainButtonText = 24.0
    /// The intensity between the minus and the plus: its width, its number and the word under it.
    public static let intensityWidth = 150.0
    public static let intensityNumber = LookType(30, line: 34)
    public static let intensityLabel = LookType(18, line: 24)

    public static let noticeWidth = 400.0
    public static let noticeTop = 120.0
    public static let noticePadding = LookPoint(32, 24)
    public static let noticeTitle = LookType(44, line: 52)
    public static let noticeLine = 20.0
}
