// Power zones and their colours. The colour of the zone is on the panels and
// in the world: the chip, the gauge, the kerb and the arch.
//
// The canvas draws zones 1, 2, 4 and 5 and a sprint's red. Zone 3 has no
// colour yet, which is an open question in docs/cycling-app.md, so the bounds
// here are the canvas's and go straight from 2 to 4.

public enum PowerZone: Int, CaseIterable, Sendable {
    case one = 1
    case two = 2
    case four = 4
    case five = 5
    /// A step ridden all out.
    case allOut = 6

    /// The zone of a power, by the share of the rider's FTP it is.
    public static func of(watts: Double, ftp: Double) -> PowerZone {
        guard ftp > 0 else { return .one }
        let share = watts / ftp
        if share < 0.56 { return .one }
        if share < 0.9 { return .two }
        if share <= 1.05 { return .four }
        return .five
    }

    /// The colour on the panels.
    public var color: VoxelColor {
        switch self {
        case .one: VoxelColor(0x6FB7FF)
        case .two: VoxelColor(0x5FD39A)
        case .four: VoxelColor(0xFFC53D)
        case .five: VoxelColor(0xFF9838)
        case .allOut: VoxelColor(0xFF6B61)
        }
    }

    /// The colour of the kerb and the arch. The world's red is not the panels' red on the canvas.
    public var worldColor: VoxelColor {
        self == .allOut ? VoxelColor(0xFF5D5D) : color
    }

    /// What the chip says.
    public var name: String {
        self == .allOut ? "All out" : "Zone \(rawValue)"
    }
}

/// The colours that grade something from easy to hard, which are the zones' from green to red.
public enum Grade: Int, CaseIterable, Sendable {
    case easy, medium, hard, hardest

    public var color: VoxelColor {
        switch self {
        case .easy: PowerZone.two.color
        case .medium: PowerZone.four.color
        case .hard: PowerZone.five.color
        case .hardest: PowerZone.allOut.color
        }
    }

    /// How steep a kilometre of a climb is, in per cent.
    public static func of(gradient: Double) -> Grade {
        if gradient < 6.2 { return .easy }
        if gradient < 7.6 { return .medium }
        if gradient < 9 { return .hard }
        return .hardest
    }
}
