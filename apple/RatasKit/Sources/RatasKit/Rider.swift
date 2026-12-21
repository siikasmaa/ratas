// The rider and the bike in 3 cm cubes, and how they move. A port of the
// canvas's rider. See "The look" in docs/cycling-app.md.
//
// The rider faces −z, +x is the rider's right and y is up. Everything is in
// metres from a point on the road under the bike, 2 cm in front of the
// cranks' axle. The rear wheel's middle is 44 cm behind it and the front
// wheel's 60 cm ahead of it.
//
// A rider is ten rigid parts. Six are cubes: the body above the legs, the
// bike, and for each leg a thigh and a shin with its shoe. Four are plain
// boxes, as on the canvas: a crank for each leg, and for each wheel eight
// spokes with a see-through disc. The tyres and rims are cubes of the bike
// and stand still. Only the spokes and the disc turn.
//
// The pose is in the body's shape, so it is chosen when the rider is made.

import Foundation

/// How the rider sits on the bike.
public enum RiderPose: String, CaseIterable, Sendable {
    /// In the saddle.
    case seated
    /// Out of the saddle and upright, on a climb.
    case climbing
    /// Out of the saddle, low and far forward.
    case sprinting

    /// How far the rider leans to each side with the pedals, in radians.
    public var sway: Double {
        self == .seated ? 0.014 : 0.05
    }

    /// Where the body's joints are.
    public var joints: RiderJoints {
        switch self {
        case .seated:
            RiderJoints(
                pelvis: SIMD3(0, 1.02, 0.17), chest: SIMD3(0, 1.33, -0.2), shoulder: SIMD3(0.175, 1.36, -0.25),
                elbow: SIMD3(0.25, 1.14, -0.36), head: SIMD3(0, 1.53, -0.38), hip: SIMD3(0.1, 0.98, 0.15))
        case .sprinting:
            RiderJoints(
                pelvis: SIMD3(0, 1.14, 0.1), chest: SIMD3(0, 1.31, -0.33), shoulder: SIMD3(0.18, 1.32, -0.38),
                elbow: SIMD3(0.31, 1.1, -0.42), head: SIMD3(0, 1.46, -0.53), hip: SIMD3(0.1, 1.09, 0.07))
        case .climbing:
            RiderJoints(
                pelvis: SIMD3(0, 1.12, 0.06), chest: SIMD3(0, 1.5, -0.2), shoulder: SIMD3(0.18, 1.53, -0.24),
                elbow: SIMD3(0.27, 1.28, -0.33), head: SIMD3(0, 1.72, -0.34), hip: SIMD3(0.1, 1.08, 0.03))
        }
    }
}

/// The joints of a pose. Those with a side are the right one, and the left is its mirror in x.
public struct RiderJoints: Equatable, Sendable {
    public var pelvis: SIMD3<Double>
    public var chest: SIMD3<Double>
    public var shoulder: SIMD3<Double>
    public var elbow: SIMD3<Double>
    /// The middle of the head. The helmet sits round it.
    public var head: SIMD3<Double>
    /// Where the thigh hangs from, before the hips rock.
    public var hip: SIMD3<Double>

    /// The hand, on the hood of the bars in every pose.
    public static let hand = SIMD3<Double>(0.215, 1.03, -0.63)

    public init(
        pelvis: SIMD3<Double>, chest: SIMD3<Double>, shoulder: SIMD3<Double>, elbow: SIMD3<Double>,
        head: SIMD3<Double>, hip: SIMD3<Double>
    ) {
        self.pelvis = pelvis
        self.chest = chest
        self.shoulder = shoulder
        self.elbow = elbow
        self.head = head
        self.hip = hip
    }
}

/// The places in a rider's palette. A cell of a rider's grid holds one of these.
public enum RiderSlot: UInt8, CaseIterable, Sendable {
    case skin = 1
    case jersey
    case band
    case trim
    case shorts
    case helmet
    case helmetStripe
    /// Socks and the uppers of the shoes.
    case shoes
    /// Tyres, bars, saddle, the soles of the shoes and the vents of the helmet.
    case black
    case frame
    /// The chainring and the sprockets.
    case chainring
    case rearLight
    case hair
}

/// The colours one rider wears and rides.
public struct RiderKit: Equatable, Sendable {
    public var skin: VoxelColor
    /// The jersey, with a band of it on the hem of the shorts and on the socks.
    public var jersey: VoxelColor
    /// The cuffs of the sleeves and a band round the chest.
    public var band: VoxelColor
    /// The gloves, three stripes up the lower back and a line over the chest band.
    public var trim: VoxelColor
    public var helmet: VoxelColor
    /// The stripe along the middle of the helmet.
    public var helmetStripe: VoxelColor
    public var frame: VoxelColor
    public var hair: VoxelColor
    /// Whether the rims are in the frame's colour. Otherwise they are black, as the tyres are.
    public var rimsMatchFrame: Bool

    public init(
        skin: VoxelColor, jersey: VoxelColor, band: VoxelColor, trim: VoxelColor, helmet: VoxelColor,
        helmetStripe: VoxelColor, frame: VoxelColor, hair: VoxelColor, rimsMatchFrame: Bool
    ) {
        self.skin = skin
        self.jersey = jersey
        self.band = band
        self.trim = trim
        self.helmet = helmet
        self.helmetStripe = helmetStripe
        self.frame = frame
        self.hair = hair
        self.rimsMatchFrame = rimsMatchFrame
    }

    /// The rider: orange and cream, on a navy frame.
    public static let rider = RiderKit(
        skin: VoxelColor(0xE0A47C), jersey: VoxelColor(0xFF5A2E), band: VoxelColor(0xFFF4DD), trim: VoxelColor(0x17304A),
        helmet: VoxelColor(0xFFF8EC), helmetStripe: VoxelColor(0xFF5A2E), frame: VoxelColor(0x17304A),
        hair: VoxelColor(0x4A2F22), rimsMatchFrame: false)

    /// The pacer: teal, on a white frame with white rims.
    public static let pacer = RiderKit(
        skin: VoxelColor(0x9C6A4A), jersey: VoxelColor(0x2FC4C9), band: VoxelColor(0x0F4F66), trim: VoxelColor(0xEAFCFF),
        helmet: VoxelColor(0x0F4F66), helmetStripe: VoxelColor(0x2FC4C9), frame: VoxelColor(0xF2F5F4),
        hair: VoxelColor(0x20160F), rimsMatchFrame: true)

    /// The second pacer, of the ride picker's picture: yellow and purple.
    public static let secondPacer = RiderKit(
        skin: VoxelColor(0xC98D68), jersey: VoxelColor(0xF2C22F), band: VoxelColor(0x3B2F63), trim: VoxelColor(0xFFFBE8),
        helmet: VoxelColor(0x3B2F63), helmetStripe: VoxelColor(0xF2C22F), frame: VoxelColor(0x3B2F63),
        hair: VoxelColor(0x1C1512), rimsMatchFrame: false)

    // What every rider has.
    public static let shorts = VoxelColor(0x1C2430)
    public static let shoes = VoxelColor(0xF6F5EF)
    public static let black = VoxelColor(0x15191F)
    public static let chainring = VoxelColor(0xC5CCD3)
    public static let rearLight = VoxelColor(0xFF2A2A)
    public static let crank = VoxelColor(0x20262E)
    public static let spoke = VoxelColor(0xE7ECEF)
    /// The disc in a wheel, which is drawn at `discOpacity`.
    public static let disc = VoxelColor(0xDFE8EE)
    public static let discOpacity: Float = 0.22

    public func color(_ slot: RiderSlot) -> VoxelColor {
        switch slot {
        case .skin: skin
        case .jersey: jersey
        case .band: band
        case .trim: trim
        case .shorts: RiderKit.shorts
        case .helmet: helmet
        case .helmetStripe: helmetStripe
        case .shoes: RiderKit.shoes
        case .black: RiderKit.black
        case .frame: frame
        case .chainring: RiderKit.chainring
        case .rearLight: RiderKit.rearLight
        case .hair: hair
        }
    }

    /// The colour of each cell value, for `voxelMesh`. Place 0 is never read.
    public var palette: [VoxelColor] {
        [VoxelColor(0)] + RiderSlot.allCases.map(color)
    }
}

/// Where a part is and how it is turned.
public struct RiderPlacement: Equatable, Sendable {
    public var position: SIMD3<Float>
    /// Where the part's own x points. With `y` and `z` these are the columns of its rotation.
    public var x: SIMD3<Float>
    public var y: SIMD3<Float>
    public var z: SIMD3<Float>

    public init(
        position: SIMD3<Float> = .zero, x: SIMD3<Float> = SIMD3(1, 0, 0), y: SIMD3<Float> = SIMD3(0, 1, 0),
        z: SIMD3<Float> = SIMD3(0, 0, 1)
    ) {
        self.position = position
        self.x = x
        self.y = y
        self.z = z
    }

    /// Where a point of the part is.
    public func point(_ p: SIMD3<Float>) -> SIMD3<Float> {
        position + turned(p)
    }

    /// Where a direction of the part points.
    public func turned(_ d: SIMD3<Float>) -> SIMD3<Float> {
        x * d.x + y * d.y + z * d.z
    }

    /// The placement of something that is placed within the part.
    public func placing(_ inner: RiderPlacement) -> RiderPlacement {
        RiderPlacement(position: point(inner.position), x: turned(inner.x), y: turned(inner.y), z: turned(inner.z))
    }
}

/// The rigid parts of a rider. A renderer makes one thing of each and moves it as a whole.
public enum RiderPartName: String, CaseIterable, Sendable {
    /// Head, helmet, torso, arms and the seat of the shorts.
    case body
    /// Frame, fork, bars, saddle, tyres, rims, chainring, sprockets and rear light.
    case bike
    case leftThigh
    /// The shin with the sock and the shoe.
    case leftShin
    case leftCrank
    case rightThigh
    case rightShin
    case rightCrank
    /// The spokes and the disc of the rear wheel.
    case rearWheel
    case frontWheel
}

/// A part made of cubes.
public struct RiderPart: Sendable {
    public let name: RiderPartName
    public let grid: VoxelGrid
    /// Where the corner of the grid's cell 0, 0, 0 is, in the part's own frame.
    public let origin: SIMD3<Float>
    /// The grid's mesh in the part's own frame, coloured by the kit.
    public let mesh: VoxelMesh
}

/// A plain box, placed within its part. No shadow falls on it.
public struct RiderBox: Equatable, Sendable {
    /// The lengths of its sides along its own x, y and z.
    public var size: SIMD3<Float>
    public var color: VoxelColor
    public var roughness: Float
    /// The cranks cast a shadow and the spokes do not.
    public var castsShadow: Bool
    public var placement: RiderPlacement
}

/// A flat round disc, placed within its part. Before it is placed it faces along z.
/// It is seen from both sides, takes no light, casts no shadow and hides nothing behind it.
public struct RiderDisc: Equatable, Sendable {
    public var radius: Float
    /// How many sides the canvas draws it with.
    public var segments: Int
    public var color: VoxelColor
    public var opacity: Float
    public var placement: RiderPlacement
}

/// A part made of plain boxes and discs.
public struct RiderPlainPart: Sendable {
    public let name: RiderPartName
    public let boxes: [RiderBox]
    public let discs: [RiderDisc]
}

/// One leg at one moment of the pedal's turn.
public struct RiderLeg: Equatable, Sendable {
    public var hip: SIMD3<Double>
    public var knee: SIMD3<Double>
    public var ankle: SIMD3<Double>
    /// The end of the crank, where the pedal would be. The canvas draws no pedal.
    public var pedal: SIMD3<Double>
    /// How far the thigh and the shin are turned about x from hanging straight down, in radians.
    public var thighTurn: Double
    public var shinTurn: Double
    /// How far the crank is turned about x from standing upright, in radians.
    public var crankTurn: Double
}

public enum RiderSide: Double, CaseIterable, Sendable {
    case left = -1
    case right = 1
}

/// How a rider moves. Every function gives the same answer for the same numbers.
public enum RiderMotion: Sendable {
    /// The pedal angle a ride starts at, in radians.
    public static let startingPedalAngle = 0.9
    /// The wheel angle a ride starts at.
    public static let startingWheelAngle = 0.0

    /// The speed that is drawn, a moment later. It follows the speed that is ridden instead of jumping to it.
    /// A step closes 1.6 of the gap for each second it lasts and never more than the whole gap, so a step of
    /// 0.625 s or more lands on the speed. The road, the wheels and the legs all go by the speed that is drawn.
    /// - Parameters:
    ///   - drawn: The speed that was drawn until now, in kilometres an hour.
    ///   - ridden: The speed to come to.
    ///   - seconds: How long since `drawn` was worked out.
    public static func drawnSpeed(_ drawn: Double, towards ridden: Double, after seconds: Double) -> Double {
        drawn + (ridden - drawn) * min(1, seconds * 1.6)
    }

    /// How fast the pedal angle grows, in radians a second. The legs stand still at half a kilometre an hour and below.
    /// - Parameters:
    ///   - cadence: Revolutions a minute.
    ///   - speed: The speed that is drawn, in kilometres an hour. See `drawnSpeed`.
    public static func pedalRate(cadence: Double, speed: Double) -> Double {
        cadence / 60 * 2 * Double.pi * (speed > 0.5 ? 1 : 0)
    }

    /// How fast the wheel angle grows at a speed in kilometres an hour, in radians a second.
    /// The speed is the one that is drawn. See `drawnSpeed`.
    public static func wheelRate(speed: Double) -> Double {
        speed / 3.6 / RiderModel.wheelRadius
    }

    /// How far the body leans to the rider's left, in radians. The bike leans the other way under it.
    public static func bodyLean(pedalAngle: Double, sway: Double) -> Double {
        sin(pedalAngle) * sway
    }

    /// How far the bike leans to the rider's left, in radians, counting the body's lean that carries it.
    public static func bikeLean(pedalAngle: Double, sway: Double) -> Double {
        bodyLean(pedalAngle: pedalAngle, sway: sway) - sin(pedalAngle) * sway * 1.8
    }

    /// A leg in the body's frame, which leans with the body.
    ///
    /// At angle 0 the left pedal is at the top, and it goes forward from there. The right is half a turn on.
    /// The knee is found from the hip and the ankle, with a thigh and a shin of 45 cm.
    public static func leg(_ side: RiderSide, pedalAngle: Double, pose: RiderPose) -> RiderLeg {
        let s = side.rawValue
        let bracket = RiderModel.bottomBracket
        let thigh = RiderModel.thighLength, shin = RiderModel.shinLength
        let turn = pedalAngle + (s > 0 ? Double.pi : 0)
        let pedalY = bracket.y + cos(turn) * RiderModel.crankLength
        let pedalZ = bracket.z - sin(turn) * RiderModel.crankLength
        let ankleY = pedalY + 0.11
        let ankleZ = pedalZ + 0.07
        // The hips rock by 1.2 cm. A hip is lowest when its pedal is furthest forward, half way down.
        let hipY = pose.joints.hip.y + sin(pedalAngle) * 0.012 * s
        let hipZ = pose.joints.hip.z
        let dy = ankleY - hipY
        let dz = ankleZ - hipZ
        // The leg is never quite straight.
        let reach = min(hypot(dy, dz), thigh + shin - 0.004)
        let toAnkle = atan2(-dz, -dy)
        let atHip = acos(min(1, (thigh * thigh + reach * reach - shin * shin) / (2 * thigh * reach)))
        let thighTurn = toAnkle + atHip
        let kneeY = hipY - cos(thighTurn) * thigh
        let kneeZ = hipZ - sin(thighTurn) * thigh
        return RiderLeg(
            hip: SIMD3(s * 0.1, hipY, hipZ),
            knee: SIMD3(s * 0.115, kneeY, kneeZ),
            ankle: SIMD3(s * 0.115, ankleY, ankleZ),
            pedal: SIMD3(s * 0.075, pedalY, pedalZ),
            thighTurn: thighTurn,
            shinTurn: atan2(kneeZ - ankleZ, kneeY - ankleY),
            crankTurn: -turn)
    }

    /// Where every part is, in the rider's frame.
    /// - Parameters:
    ///   - pedalAngle: In radians. See `leg`.
    ///   - wheelAngle: How far the wheels have rolled, in radians.
    ///   - sway: The lean to each side, in radians. The pose's own when left out.
    public static func placements(
        pose: RiderPose, pedalAngle: Double, wheelAngle: Double, sway: Double? = nil
    ) -> [RiderPartName: RiderPlacement] {
        let sway = sway ?? pose.sway
        let body = Frame(turn: .aboutZ(bodyLean(pedalAngle: pedalAngle, sway: sway)))
        let bike = body.placing(Frame(turn: .aboutZ(-sin(pedalAngle) * sway * 1.8)))
        var all: [RiderPartName: RiderPlacement] = [.body: body.placement, .bike: bike.placement]
        // The legs and the cranks lean with the body, not with the bike.
        for side in RiderSide.allCases {
            let limb = leg(side, pedalAngle: pedalAngle, pose: pose)
            let bracket = RiderModel.bottomBracket
            let middle = SIMD3(limb.pedal.x, (limb.pedal.y + bracket.y) / 2, (limb.pedal.z + bracket.z) / 2)
            let left = side == .left
            all[left ? .leftThigh : .rightThigh] = body.placing(Frame(position: limb.hip, turn: .aboutX(limb.thighTurn))).placement
            all[left ? .leftShin : .rightShin] = body.placing(Frame(position: limb.knee, turn: .aboutX(limb.shinTurn))).placement
            all[left ? .leftCrank : .rightCrank] = body.placing(Frame(position: middle, turn: .aboutX(limb.crankTurn))).placement
        }
        let rolled = Turn.aboutX(-wheelAngle)
        all[.rearWheel] = bike.placing(Frame(position: RiderModel.rearWheel, turn: rolled)).placement
        all[.frontWheel] = bike.placing(Frame(position: RiderModel.frontWheel, turn: rolled)).placement
        return all
    }
}

/// A rider and a bike, made of cubes in a kit and a pose.
public struct RiderModel: Sendable {
    /// The edge of a cube, in metres.
    public static let cube: Float = 0.03
    /// How far a cube's shade may be from 1, either way.
    public static let jitter: Float = 0.035
    /// How rough the cubes' surface is. The cubes cast shadows and take them.
    public static let roughness: Float = 0.6
    /// How much the cubes' edges are rounded in the light.
    public static let bevel: Float = 0.5

    /// The axle of the cranks.
    public static let bottomBracket = SIMD3<Double>(0, 0.28, 0.02)
    /// The middle of each wheel. They are 1.04 m apart.
    public static let rearWheel = SIMD3<Double>(0, 0.345, 0.44)
    public static let frontWheel = SIMD3<Double>(0, 0.345, -0.6)
    /// The radius a wheel rolls on.
    public static let wheelRadius = 0.345
    public static let crankLength = 0.17
    /// From hip to knee, and from knee to ankle.
    public static let thighLength = 0.45
    public static let shinLength = 0.45

    /// Where the rider is on the road: on the centre line, on every artboard.
    public static let roadPosition = SIMD3<Float>(0, 0, 0)
    /// Where the rear wheel touches the road.
    public static let rearContact = SIMD3<Float>(0, 0, 0.44)
    /// Where the dust starts from: just above the road behind that, across 12 cm.
    public static let dustStart = SIMD3<Float>(0, 0.04, 0.55)
    public static let dustWidth: Float = 0.12

    public let kit: RiderKit
    public let pose: RiderPose
    /// The six parts made of cubes: the body, the bike, and a thigh and a shin for each leg.
    public let parts: [RiderPart]
    /// The four parts made of plain boxes: a crank for each leg, and the spokes and disc of each wheel.
    public let plainParts: [RiderPlainPart]

    public init(kit: RiderKit = .rider, pose: RiderPose = .seated) {
        self.kit = kit
        self.pose = pose
        let palette = kit.palette
        func part(_ name: RiderPartName, _ carved: Carved) -> RiderPart {
            RiderPart(
                name: name, grid: carved.grid, origin: carved.origin,
                mesh: voxelMesh(
                    carved.grid, size: RiderModel.cube, origin: carved.origin, palette: palette,
                    jitter: RiderModel.jitter, bottom: true))
        }
        let thigh = part(.leftThigh, carveThigh())
        let shin = part(.leftShin, carveShin())
        parts = [
            part(.body, carveBody(pose.joints)),
            part(.bike, carveBike(rimsMatchFrame: kit.rimsMatchFrame)),
            thigh,
            shin,
            RiderPart(name: .rightThigh, grid: thigh.grid, origin: thigh.origin, mesh: thigh.mesh),
            RiderPart(name: .rightShin, grid: shin.grid, origin: shin.origin, mesh: shin.mesh),
        ]
        // A crank's box is as long as the crank, with its middle halfway along.
        let crank = RiderBox(
            size: SIMD3(0.025, Float(RiderModel.crankLength), 0.035), color: RiderKit.crank, roughness: 0.4,
            castsShadow: true, placement: RiderPlacement())
        // Eight spokes across the whole wheel, each a sixteenth of a turn on from the last.
        let spokes = (0..<8).map { spoke in
            RiderBox(
                size: SIMD3(0.012, 0.56, 0.012), color: RiderKit.spoke, roughness: 0.5, castsShadow: false,
                placement: Frame(turn: .aboutX(Double(spoke) * Double.pi / 8)).placement)
        }
        let disc = RiderDisc(
            radius: 0.29, segments: 28, color: RiderKit.disc, opacity: RiderKit.discOpacity,
            placement: Frame(turn: .aboutY(Double.pi / 2)).placement)
        plainParts = [
            RiderPlainPart(name: .leftCrank, boxes: [crank], discs: []),
            RiderPlainPart(name: .rightCrank, boxes: [crank], discs: []),
            RiderPlainPart(name: .rearWheel, boxes: spokes, discs: [disc]),
            RiderPlainPart(name: .frontWheel, boxes: spokes, discs: [disc]),
        ]
    }

    /// Where every part is, in the rider's frame. See `RiderMotion.placements`.
    public func placements(pedalAngle: Double, wheelAngle: Double, sway: Double? = nil) -> [RiderPartName: RiderPlacement] {
        RiderMotion.placements(pose: pose, pedalAngle: pedalAngle, wheelAngle: wheelAngle, sway: sway)
    }
}

/// Another rider on the road, ahead of the rider.
public struct RiderPacer: Equatable, Sendable {
    public var kit: RiderKit
    /// Metres to the rider's right. A pacer on the left has less than 0.
    public var right: Double
    /// Metres ahead of the rider.
    public var ahead: Double

    public init(kit: RiderKit = .pacer, right: Double, ahead: Double) {
        self.kit = kit
        self.right = right
        self.ahead = ahead
    }

    /// The canvas's one pacer, on the Apple TV's threshold artboard: a lane to the left and 11 m ahead.
    public static let threshold = RiderPacer(right: -1.3, ahead: 11)

    /// A pacer stays in the saddle while the rider climbs, and is otherwise as the rider is.
    public static func pose(beside rider: RiderPose) -> RiderPose {
        rider == .climbing ? .seated : rider
    }

    /// How far a pacer leans. It is the rider's sway, also for a pacer that stays in the saddle.
    public static func sway(beside rider: RiderPose) -> Double {
        rider.sway
    }

    /// A pacer's pedal angle, which is ahead of the rider's so that they do not pedal in step.
    /// Its wheels turn as the rider's do.
    /// - Parameters:
    ///   - rider: The rider's pedal angle, in radians.
    ///   - number: 1 for the first pacer, 2 for the second.
    public static func pedalAngle(beside rider: Double, number: Int) -> Double {
        rider + Double(number) * 1.9
    }

    /// Where the pacer is, in the rider's frame. It drifts half a metre forward and back, once in about 21 s.
    ///
    /// This is on the straight road. The canvas bends every rider's cubes with the road, corner by corner,
    /// so a pacer ahead goes round the bend and up the hill with it. It leaves the pacer's cranks, spokes
    /// and discs where they were, which at 11 m ahead is some centimetres off. Bend the whole pacer.
    /// - Parameters:
    ///   - time: Seconds since the ride was first drawn.
    ///   - number: 1 for the first pacer, 2 for the second.
    public func position(time: Double, number: Int) -> SIMD3<Float> {
        SIMD3(Float(right), 0, Float(-ahead + sin(time * 0.3 + Double(number)) * 0.5))
    }
}

// MARK: - Turning

private struct Turn {
    var x: SIMD3<Double>
    var y: SIMD3<Double>
    var z: SIMD3<Double>

    static func aboutX(_ angle: Double) -> Turn {
        Turn(x: SIMD3(1, 0, 0), y: SIMD3(0, cos(angle), sin(angle)), z: SIMD3(0, -sin(angle), cos(angle)))
    }

    static func aboutY(_ angle: Double) -> Turn {
        Turn(x: SIMD3(cos(angle), 0, -sin(angle)), y: SIMD3(0, 1, 0), z: SIMD3(sin(angle), 0, cos(angle)))
    }

    static func aboutZ(_ angle: Double) -> Turn {
        Turn(x: SIMD3(cos(angle), sin(angle), 0), y: SIMD3(-sin(angle), cos(angle), 0), z: SIMD3(0, 0, 1))
    }

    func turned(_ d: SIMD3<Double>) -> SIMD3<Double> {
        x * d.x + y * d.y + z * d.z
    }
}

private struct Frame {
    var position = SIMD3<Double>(0, 0, 0)
    var turn: Turn

    func placing(_ inner: Frame) -> Frame {
        Frame(
            position: position + turn.turned(inner.position),
            turn: Turn(x: turn.turned(inner.turn.x), y: turn.turned(inner.turn.y), z: turn.turned(inner.turn.z)))
    }

    var placement: RiderPlacement {
        RiderPlacement(position: SIMD3<Float>(position), x: SIMD3<Float>(turn.x), y: SIMD3<Float>(turn.y), z: SIMD3<Float>(turn.z))
    }
}

// MARK: - Carving

private typealias Point = SIMD3<Double>

private struct Carved {
    var grid: VoxelGrid
    var origin: SIMD3<Float>
}

/// Fills a grid over a box in space, asking for each cube's middle what is there.
/// The grid has an empty cell all round, which the mesh needs.
private func carve(from low: Point, to high: Point, _ slot: (Point) -> RiderSlot?) -> Carved {
    let cube = 0.03
    func cells(_ span: Double) -> Int { Int((span / cube).rounded(.up)) + 2 }
    var grid = VoxelGrid(nx: cells(high.x - low.x), ny: cells(high.y - low.y), nz: cells(high.z - low.z))
    for z in 1..<(grid.nz - 1) {
        for y in 1..<(grid.ny - 1) {
            for x in 1..<(grid.nx - 1) {
                let middle = Point(low.x + (Double(x) - 0.5) * cube, low.y + (Double(y) - 0.5) * cube, low.z + (Double(z) - 0.5) * cube)
                grid[x, y, z] = slot(middle)?.rawValue ?? 0
            }
        }
    }
    return Carved(grid: grid, origin: SIMD3<Float>(Point(low.x - cube, low.y - cube, low.z - cube)))
}

private func length(_ a: Double, _ b: Double, _ c: Double = 0) -> Double {
    (a * a + b * b + c * c).squareRoot()
}

/// A rod with round ends between two points, which may be thicker at one end.
/// Gives how far outside it a point is, below 0 when inside, and how far along it, from 0 to 1.
/// `wide` stretches the rod sideways.
private func rod(
    _ p: Point, _ a: Point, _ b: Point, _ radiusA: Double, _ radiusB: Double, wide: Double = 1
) -> (outside: Double, along: Double) {
    let px = p.x / wide - a.x / wide, py = p.y - a.y, pz = p.z - a.z
    let dx = (b.x - a.x) / wide, dy = b.y - a.y, dz = b.z - a.z
    let squared = dx * dx + dy * dy + dz * dz
    let along = min(1, max(0, (px * dx + py * dy + pz * dz) / (squared == 0 ? 1 : squared)))
    return (length(px - dx * along, py - dy * along, pz - dz * along) - (radiusA + (radiusB - radiusA) * along), along)
}

/// Whether a point is inside a rod of one thickness.
private func tube(_ p: Point, _ a: Point, _ b: Point, _ radius: Double = 0.019) -> Bool {
    rod(p, a, b, radius, radius).outside < 0
}

private func mirrored(_ p: Point) -> Point {
    Point(abs(p.x), p.y, p.z)
}

private func carveBody(_ joints: RiderJoints) -> Carved {
    let head = joints.head, chest = joints.chest, shoulder = joints.shoulder, elbow = joints.elbow, pelvis = joints.pelvis
    return carve(from: Point(-0.42, 0.86, -0.82), to: Point(0.42, 1.95, 0.42)) { p in
        let side = mirrored(p)
        let h = Point(p.x, p.y - head.y, p.z - head.z)
        // The helmet: an egg over the head, cut level below and higher towards the front.
        if length(h.x / 0.125, (h.y - 0.03) / 0.125, (h.z - 0.02) / 0.175) < 1, h.y > -0.01 + max(0, -h.z) * 0.1 {
            if abs(h.x) > 0.03, abs(h.x) < 0.065, h.y > 0.03 { return .black }
            return abs(h.x) < 0.03 ? .helmetStripe : .helmet
        }
        // The head, with hair at the back.
        if length(h.x / 0.09, (h.y + 0.02) / 0.12, h.z / 0.105) < 1 {
            return h.z > 0.02 && h.y > -0.07 ? .hair : .skin
        }
        // The neck.
        if rod(p, Point(0, chest.y + 0.02, chest.z - 0.04), Point(0, head.y - 0.05, head.z + 0.02), 0.06, 0.055).outside < 0 {
            return .skin
        }
        // The upper arm: sleeve, cuff, skin.
        let upperArm = rod(side, shoulder, elbow, 0.068, 0.05)
        if upperArm.outside < 0 {
            return upperArm.along > 0.72 ? .skin : upperArm.along > 0.58 ? .band : .jersey
        }
        // The forearm, down to the glove on the hood.
        let forearm = rod(side, elbow, RiderJoints.hand, 0.047, 0.038)
        if forearm.outside < 0 {
            return forearm.along > 0.82 ? .trim : .skin
        }
        // The torso, wider than it is deep, and the shoulders across its top.
        let torso = rod(p, pelvis, chest, 0.135, 0.14, wide: 1.32)
        let shoulders = rod(
            side, Point(0.02, shoulder.y - 0.02, shoulder.z), Point(shoulder.x - 0.01, shoulder.y, shoulder.z), 0.1, 0.08)
        if torso.outside < 0 || shoulders.outside < 0 {
            // How far up the back, from the pelvis at 0 to the chest at 1.
            let up = shoulders.outside < 0 && torso.outside >= 0 ? 1 : torso.along
            if up < 0.14 { return .shorts }
            if up < 0.36 { return abs(p.x) < 0.018 || abs(abs(p.x) - 0.1) < 0.015 ? .trim : .jersey }
            if up > 0.52, up < 0.66 { return .band }
            if up >= 0.66, up < 0.74 { return .trim }
            return .jersey
        }
        // The seat of the shorts.
        let seat = rod(side, Point(0.02, pelvis.y - 0.02, pelvis.z - 0.02), Point(0.085, pelvis.y - 0.05, pelvis.z), 0.11, 0.095)
        return seat.outside < 0 ? .shorts : nil
    }
}

private func carveBike(rimsMatchFrame: Bool) -> Carved {
    let bracket = RiderModel.bottomBracket, rear = RiderModel.rearWheel, front = RiderModel.frontWheel
    return carve(from: Point(-0.3, 0, -1), to: Point(0.3, 1.12, 0.85)) { p in
        let side = mirrored(p)
        let fromRear = length(p.y - rear.y, p.z - rear.z)
        let fromFront = length(p.y - front.y, p.z - front.z)
        if abs(p.x) < 0.022 {
            if abs(fromRear - 0.33) < 0.018 || abs(fromFront - 0.33) < 0.018 { return .black }
            if abs(fromRear - 0.295) < 0.02 || abs(fromFront - 0.295) < 0.02 { return rimsMatchFrame ? .frame : .black }
        }
        // The rear light, under the back of the saddle.
        if length(p.x, p.y - 0.9, p.z - 0.26) < 0.03 { return .rearLight }
        // The saddle, narrow at the nose.
        if side.x < 0.075, abs(p.y - 0.965) < 0.022, p.z > 0.06, p.z < 0.31, side.x < 0.02 + (p.z - 0.04) * 0.28 { return .black }
        // Top tube, down tube, seat tube, chain stays, seat stays and fork.
        if tube(p, Point(0, 0.9, 0.17), Point(0, 0.89, -0.42), 0.022)
            || tube(p, bracket, Point(0, 0.8, -0.44), 0.028)
            || tube(p, bracket, Point(0, 0.96, 0.19), 0.02)
            || tube(side, Point(0.03, 0.28, 0.06), Point(0.06, 0.345, 0.44))
            || tube(side, Point(0.02, 0.84, 0.17), Point(0.06, 0.345, 0.44))
            || tube(side, Point(0.02, 0.82, -0.44), Point(0.055, 0.345, -0.6), 0.021)
        {
            return .frame
        }
        // Stem, the top of the bars, the hoods and the drops.
        if tube(p, Point(0, 0.82, -0.44), Point(0, 1, -0.4), 0.024)
            || tube(side, Point(0, 1, -0.47), Point(0.21, 1, -0.5))
            || tube(side, Point(0.21, 1, -0.5), Point(0.21, 1.01, -0.64), 0.022)
            || tube(side, Point(0.21, 0.99, -0.62), Point(0.215, 0.87, -0.56))
            || tube(side, Point(0.215, 0.87, -0.56), Point(0.22, 0.87, -0.46))
        {
            return .black
        }
        // The chainring, a ring on the right, and the sprockets at the rear axle.
        if p.x > 0.04, p.x < 0.07, abs(length(p.y - bracket.y, p.z - bracket.z) - 0.085) < 0.016 { return .chainring }
        if p.x > 0.04, p.x < 0.1, length(p.y - rear.y, p.z - rear.z) < 0.05 { return .chainring }
        return nil
    }
}

/// A thigh hanging straight down from the hip, which is at 0, 0, 0.
private func carveThigh() -> Carved {
    carve(from: Point(-0.12, -0.5, -0.12), to: Point(0.12, 0.1, 0.12)) { p in
        let leg = rod(p, Point(0, 0, 0), Point(0, -RiderModel.thighLength, 0), 0.092, 0.06)
        guard leg.outside < 0 else { return nil }
        return leg.along > 0.74 ? .skin : leg.along > 0.64 ? .jersey : .shorts
    }
}

/// A shin hanging straight down from the knee, which is at 0, 0, 0, with the shoe under the ankle.
private func carveShin() -> Carved {
    let ankle = -RiderModel.shinLength
    return carve(from: Point(-0.12, -0.62, -0.22), to: Point(0.12, 0.08, 0.14)) { p in
        // The shoe points forward, and has a black sole.
        if abs(p.x) < 0.045, p.y < ankle, p.y > ankle - 0.085, p.z > -0.2, p.z < 0.075 {
            return p.y < ankle - 0.06 ? .black : .shoes
        }
        let leg = rod(p, Point(0, 0, 0), Point(0, ankle, 0), 0.06, 0.036)
        let calf = rod(p, Point(0, -0.12, 0.025), Point(0, -0.2, 0.02), 0.056, 0.05)
        guard leg.outside < 0 || calf.outside < 0 else { return nil }
        // The sock, with a band of the jersey's colour.
        if leg.along > 0.66 { return leg.along > 0.72 && leg.along < 0.78 ? .jersey : .shoes }
        return .skin
    }
}
