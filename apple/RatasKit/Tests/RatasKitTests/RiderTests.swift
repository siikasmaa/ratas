import Foundation
import Testing
@testable import RatasKit

// fixtures/rider.json holds what the canvas's own rider builder gives, run under
// Node with the canvas's own three.js. It uses the canvas's names: the poses are
// sit, climb and sprint, and the kits are you, pacer and third.

private struct RiderFixture: Decodable {
    struct Kit: Decodable {
        var skin, a, b, c, helmet, helmet2, frame, hair: String
        var rim: Bool
    }

    struct Pose: Decodable {
        var pel, chest, sho, elb, head, hip: [Double]
    }

    struct Part: Decodable {
        var size: [Int]
        var origin: [Float]
        /// How many cells hold each place of the palette.
        var counts: [Int]
        var hash: UInt32
        /// The lowest and the highest cell that holds something.
        var cells: [[Int]]
        var faces: Int
        /// The squares whose diagonal goes the other way.
        var flipped: Int
        /// A hash over every corner in whole millimetres, then over the order the corners are joined in.
        var mesh: UInt32
        var bounds: [[Float]]
        /// The mean of the corners' colours.
        var colour: [Float]
    }

    struct Rider: Decodable {
        var kit, pose: String
        var palette: [String]
        var parts: [String: Part]
    }

    struct Motion: Decodable {
        struct Sample: Decodable {
            var step: Int
            var wheel: Double
            var at: [[Float]]
        }

        var pose: String
        var sway: Double
        var parts: [String]
        var samples: [Sample]
    }

    struct Plain: Decodable {
        struct Cubes: Decodable {
            var roughness, bevel: Float
            var castsShadow, takesShadow: Bool
        }

        struct Box: Decodable {
            var size: [Float]
            var colour: String
            var roughness: Float
            var castsShadow: Bool
            var count: Int?
        }

        struct Disc: Decodable {
            var radius: Float
            var segments: Int
            var colour: String
            var opacity: Float
            /// What three.js calls the disc's material, and which sides of it are drawn: 2 is both.
            var material: String
            var side: Int
            var depthWrite, castsShadow: Bool
        }

        var cubes: Cubes
        var crank, spoke: Box
        var disc: Disc
        var wheels: [String: [Double]]
    }

    struct Spokes: Decodable {
        var pedal, wheel: Double
        var rear, front: [[Float]]
    }

    struct Rate: Decodable {
        var cadence, speed, pedal, wheel: Double
    }

    struct Riding: Decodable {
        struct Rider: Decodable {
            var kit, pose: String
            var at: [Float]
            var pedal, sway: Double
        }

        var pose: String
        var time: Double
        var riders: [Rider]
    }

    struct Dust: Decodable {
        var low, high: [Float]
    }

    struct Start: Decodable {
        var pedal, wheel: Double
    }

    struct Eased: Decodable {
        var drawn, ridden, seconds, after: Double
    }

    struct Page: Decodable {
        struct Pacer: Decodable {
            var x, ahead: Double
            var kit: String?
        }

        var pacers: [Pacer]
    }

    var cube, jitter: Float
    var bottom: Bool
    var kits: [String: Kit]
    var poses: [String: Pose]
    var start: Start
    var page: Page
    var riders: [Rider]
    var motion: [Motion]
    var plain: Plain
    var spokes: Spokes
    var rates: [Rate]
    var eased: [Eased]
    var riding: [Riding]
    var dust: Dust
}

private func reference(file: String = #filePath) throws -> RiderFixture {
    let root = URL(fileURLWithPath: file).appending(path: "../../../../..").standardized
    return try JSONDecoder().decode(RiderFixture.self, from: Data(contentsOf: root.appending(path: "fixtures/rider.json")))
}

private let poses: [String: RiderPose] = ["sit": .seated, "climb": .climbing, "sprint": .sprinting]
private let kits: [String: RiderKit] = ["you": .rider, "pacer": .pacer, "third": .secondPacer]

private func color(_ text: String) -> VoxelColor? {
    UInt32(text.dropFirst(), radix: 16).map(VoxelColor.init)
}

private func point(_ values: [Double]) -> SIMD3<Double> {
    SIMD3(values[0], values[1], values[2])
}

private func near(_ a: Float, _ b: Float) -> Bool {
    abs(a - b) < 0.00006
}

private func near(_ a: SIMD3<Float>, _ b: [Float]) -> Bool {
    b.count == 3 && near(a.x, b[0]) && near(a.y, b[1]) && near(a.z, b[2])
}

/// A placement as the fixture writes it.
private func flat(_ p: RiderPlacement) -> [Float] {
    [p.position, p.x, p.y, p.z].flatMap { [$0.x, $0.y, $0.z] }
}

private func near(_ p: RiderPlacement?, _ expected: [Float]) -> Bool {
    guard let p, expected.count == 12 else { return false }
    return zip(flat(p), expected).allSatisfy { near($0, $1) }
}

private func hash<S: Sequence<UInt32>>(_ values: S) -> UInt32 {
    values.reduce(0x811C_9DC5) { ($0 ^ $1) &* 0x0100_0193 }
}

private func cellHash(_ grid: VoxelGrid) -> UInt32 {
    hash(grid.cells.lazy.map(UInt32.init))
}

/// Every corner in whole millimetres, then the order the corners are joined in.
private func meshHash(_ mesh: VoxelMesh) -> UInt32 {
    let corners = mesh.positions.flatMap { p in
        [p.x, p.y, p.z].map { UInt32(bitPattern: Int32(($0 * 1000).rounded())) }
    }
    return hash(corners + mesh.indices)
}

@Test func theKitsAreTheCanvass() throws {
    let fixture = try reference()
    #expect(fixture.kits.count == 3)
    for (name, expected) in fixture.kits {
        let kit = try #require(kits[name])
        #expect(kit.skin == color(expected.skin))
        #expect(kit.jersey == color(expected.a))
        #expect(kit.band == color(expected.b))
        #expect(kit.trim == color(expected.c))
        #expect(kit.helmet == color(expected.helmet))
        #expect(kit.helmetStripe == color(expected.helmet2))
        #expect(kit.frame == color(expected.frame))
        #expect(kit.hair == color(expected.hair))
        #expect(kit.rimsMatchFrame == expected.rim)
    }
    // The palette the canvas hands its mesher, which has the colours every rider shares.
    for rider in fixture.riders {
        let kit = try #require(kits[rider.kit])
        #expect(kit.palette.count == 14)
        #expect(Array(kit.palette.dropFirst()) == rider.palette.compactMap(color))
    }
    #expect(RiderKit.rider.color(.shorts) == VoxelColor(0x1C2430))
    #expect(RiderKit.pacer.color(.rearLight) == VoxelColor(0xFF2A2A))
}

@Test func thePosesAreTheCanvass() throws {
    let fixture = try reference()
    #expect(fixture.poses.count == RiderPose.allCases.count)
    for (name, expected) in fixture.poses {
        let joints = try #require(poses[name]).joints
        #expect(joints.pelvis == point(expected.pel))
        #expect(joints.chest == point(expected.chest))
        #expect(joints.shoulder == point(expected.sho))
        #expect(joints.elbow == point(expected.elb))
        #expect(joints.head == point(expected.head))
        #expect(joints.hip.y == expected.hip[0])
        #expect(joints.hip.z == expected.hip[1])
    }
}

/// The parts of a model by the names the fixture has for the four grids.
private func grids(_ model: RiderModel) -> [String: RiderPart] {
    var found: [String: RiderPart] = [:]
    for part in model.parts {
        switch part.name {
        case .body: found["body"] = part
        case .bike: found["bike"] = part
        case .leftThigh: found["thigh"] = part
        case .leftShin: found["shin"] = part
        default: break
        }
    }
    return found
}

@Test func everyPartHasTheCanvassCubes() throws {
    let fixture = try reference()
    #expect(RiderModel.cube == fixture.cube)
    #expect(fixture.riders.count == 5)
    for rider in fixture.riders {
        let model = RiderModel(kit: try #require(kits[rider.kit]), pose: try #require(poses[rider.pose]))
        let parts = grids(model)
        #expect(rider.parts.count == 4)
        for (name, expected) in rider.parts {
            let part = try #require(parts[name])
            let grid = part.grid
            #expect([grid.nx, grid.ny, grid.nz] == expected.size, "\(rider.kit) \(rider.pose) \(name)")
            #expect(near(part.origin, expected.origin))
            var counts = [Int](repeating: 0, count: 14)
            var low = [grid.nx, grid.ny, grid.nz]
            var high = [-1, -1, -1]
            for z in 0..<grid.nz {
                for y in 0..<grid.ny {
                    for x in 0..<grid.nx where grid[x, y, z] != 0 {
                        counts[Int(grid[x, y, z])] += 1
                        low = [min(low[0], x), min(low[1], y), min(low[2], z)]
                        high = [max(high[0], x), max(high[1], y), max(high[2], z)]
                    }
                }
            }
            #expect(counts == expected.counts, "\(rider.kit) \(rider.pose) \(name)")
            #expect([low, high] == expected.cells, "\(rider.kit) \(rider.pose) \(name)")
            #expect(cellHash(grid) == expected.hash, "\(rider.kit) \(rider.pose) \(name)")
        }
    }
}

@Test func everyPartHasTheCanvassMesh() throws {
    let fixture = try reference()
    #expect(RiderModel.jitter == fixture.jitter)
    #expect(fixture.bottom)
    #expect(RiderModel.roughness == fixture.plain.cubes.roughness)
    #expect(RiderModel.bevel == fixture.plain.cubes.bevel)
    #expect(fixture.plain.cubes.castsShadow && fixture.plain.cubes.takesShadow)
    for rider in fixture.riders {
        let model = RiderModel(kit: try #require(kits[rider.kit]), pose: try #require(poses[rider.pose]))
        let parts = grids(model)
        for (name, expected) in rider.parts {
            let mesh = try #require(parts[name]).mesh
            let label = Comment(rawValue: "\(rider.kit) \(rider.pose) \(name)")
            #expect(mesh.faces == expected.faces, label)
            let flipped = stride(from: 0, to: mesh.indices.count, by: 6).filter { mesh.indices[$0] % 4 == 1 }.count
            #expect(flipped == expected.flipped, label)
            #expect(meshHash(mesh) == expected.mesh, label)
            var low = SIMD3<Float>(repeating: .infinity)
            var high = SIMD3<Float>(repeating: -.infinity)
            var sum = SIMD3<Double>(0, 0, 0)
            for corner in mesh.positions.indices {
                low = pointwiseMin(low, mesh.positions[corner])
                high = pointwiseMax(high, mesh.positions[corner])
                sum += SIMD3<Double>(mesh.colors[corner])
            }
            #expect(near(low, expected.bounds[0]), label)
            #expect(near(high, expected.bounds[1]), label)
            #expect(near(SIMD3<Float>(sum / Double(mesh.positions.count)), expected.colour), label)
        }
    }
}

@Test func theTwoLegsAreTheSameCubes() {
    let model = RiderModel()
    #expect(model.parts.map(\.name) == [.body, .bike, .leftThigh, .leftShin, .rightThigh, .rightShin])
    #expect(model.plainParts.map(\.name) == [.leftCrank, .rightCrank, .rearWheel, .frontWheel])
    #expect(model.parts[2].grid.cells == model.parts[4].grid.cells)
    #expect(model.parts[3].mesh.positions == model.parts[5].mesh.positions)
    // Every part has a placement, and no placement is for something else.
    let placed = model.placements(pedalAngle: 1, wheelAngle: 2)
    #expect(Set(placed.keys) == Set(RiderPartName.allCases))
    #expect(Set(model.parts.map(\.name) + model.plainParts.map(\.name)) == Set(RiderPartName.allCases))
}

@Test func thePartsMoveAsOnTheCanvas() throws {
    let fixture = try reference()
    #expect(fixture.motion.count == 3)
    for motion in fixture.motion {
        let pose = try #require(poses[motion.pose])
        // The canvas takes the sway from the pose of the ride.
        #expect(pose.sway == motion.sway)
        #expect(motion.samples.count == 12)
        for sample in motion.samples {
            let pedal = Double(sample.step) * Double.pi / 6
            let placed = RiderMotion.placements(pose: pose, pedalAngle: pedal, wheelAngle: sample.wheel)
            #expect(placed.count == motion.parts.count)
            for (name, expected) in zip(motion.parts, sample.at) {
                let part = try #require(RiderPartName(rawValue: name))
                let found = placed[part]
                #expect(near(found, expected), "\(motion.pose) at \(sample.step * 30)°: \(name) is \(found.map(flat) ?? []), not \(expected)")
            }
        }
    }
}

@Test func theCranksSpokesAndDiscsAreTheCanvassBoxes() throws {
    let fixture = try reference()
    let model = RiderModel()
    let plain = Dictionary(uniqueKeysWithValues: model.plainParts.map { ($0.name, $0) })
    for name in [RiderPartName.leftCrank, .rightCrank] {
        let crank = try #require(plain[name])
        #expect(crank.discs.isEmpty)
        #expect(crank.boxes.count == 1)
        let box = try #require(crank.boxes.first)
        #expect(near(box.size, fixture.plain.crank.size))
        #expect(box.color == color(fixture.plain.crank.colour))
        #expect(box.roughness == fixture.plain.crank.roughness)
        #expect(box.castsShadow == fixture.plain.crank.castsShadow)
        #expect(box.placement == RiderPlacement())
    }
    // The disc is as `RiderDisc` says: unlit, seen from both sides, and neither hiding nor shading anything.
    #expect(fixture.plain.disc.material == "MeshBasicMaterial")
    #expect(fixture.plain.disc.side == 2)
    #expect(!fixture.plain.disc.depthWrite && !fixture.plain.disc.castsShadow)
    #expect(RiderModel.rearWheel == point(try #require(fixture.plain.wheels["rear"])))
    #expect(RiderModel.frontWheel == point(try #require(fixture.plain.wheels["front"])))

    // Each spoke and disc where the canvas draws it, with the wheel turned and the bike leaning.
    let placed = model.placements(pedalAngle: fixture.spokes.pedal, wheelAngle: fixture.spokes.wheel)
    for (name, expected) in [(RiderPartName.rearWheel, fixture.spokes.rear), (.frontWheel, fixture.spokes.front)] {
        let wheel = try #require(plain[name])
        let at = try #require(placed[name])
        #expect(wheel.boxes.count == fixture.plain.spoke.count)
        #expect(wheel.discs.count == 1)
        #expect(expected.count == wheel.boxes.count + wheel.discs.count)
        for (box, drawn) in zip(wheel.boxes, expected) {
            #expect(near(box.size, fixture.plain.spoke.size))
            #expect(box.color == color(fixture.plain.spoke.colour))
            #expect(box.roughness == fixture.plain.spoke.roughness)
            #expect(box.castsShadow == fixture.plain.spoke.castsShadow)
            #expect(near(at.placing(box.placement), drawn), "\(name) spoke")
        }
        let disc = try #require(wheel.discs.first)
        #expect(disc.radius == fixture.plain.disc.radius)
        #expect(disc.segments == fixture.plain.disc.segments)
        #expect(disc.color == color(fixture.plain.disc.colour))
        #expect(disc.opacity == fixture.plain.disc.opacity)
        #expect(near(at.placing(disc.placement), try #require(expected.last)), "\(name) disc")
    }
}

@Test func thePedalsAndTheWheelsTurnAsFastAsTheCanvass() throws {
    let fixture = try reference()
    #expect(fixture.rates.count == 7)
    for rate in fixture.rates {
        // The fixture is one second of the canvas's frame loop.
        #expect(abs(RiderMotion.pedalRate(cadence: rate.cadence, speed: rate.speed) - rate.pedal) < 0.00006)
        #expect(abs(RiderMotion.wheelRate(speed: rate.speed) - rate.wheel) < 0.00006)
    }
    // At 90 turns a minute the pedals go round in two thirds of a second.
    #expect(abs(RiderMotion.pedalRate(cadence: 90, speed: 30) * 2 / 3 - 2 * Double.pi) < 1e-12)
    #expect(RiderMotion.pedalRate(cadence: 90, speed: 0.5) == 0)
}

@Test func theSpeedThatIsDrawnFollowsTheSpeedThatIsRidden() throws {
    let fixture = try reference()
    #expect(fixture.eased.count == 6)
    for step in fixture.eased {
        // The fixture is one step of the canvas's frame loop.
        let after = RiderMotion.drawnSpeed(step.drawn, towards: step.ridden, after: step.seconds)
        #expect(abs(after - step.after) < 0.00006, "\(step)")
    }
    // A long step lands on the speed and does not go past it.
    #expect(RiderMotion.drawnSpeed(12, towards: 48, after: 0.625) == 48)
    #expect(RiderMotion.drawnSpeed(12, towards: 48, after: 5) == 48)
    #expect(RiderMotion.drawnSpeed(30, towards: 30, after: 0.1) == 30)
}

@Test func pacersRideWhereTheCanvasPutsThem() throws {
    let fixture = try reference()
    #expect(fixture.start.pedal == RiderMotion.startingPedalAngle)
    #expect(fixture.start.wheel == RiderMotion.startingWheelAngle)
    // The one pacer the canvas's pages have, on the threshold artboard.
    #expect(fixture.page.pacers.count == 1)
    let drawn = try #require(fixture.page.pacers.first)
    #expect(drawn.kit == nil)
    #expect(RiderPacer.threshold == RiderPacer(kit: .pacer, right: drawn.x, ahead: drawn.ahead))
    #expect(fixture.riding.count == 3)
    for riding in fixture.riding {
        let pose = try #require(poses[riding.pose])
        let rider = try #require(riding.riders.first)
        #expect(near(RiderModel.roadPosition, rider.at))
        #expect(rider.pose == riding.pose)
        #expect(rider.pedal == RiderMotion.startingPedalAngle)
        #expect(rider.sway == pose.sway)
        // The canvas was given two pacers here: the threshold artboard's, and a second one to the right.
        let pacers = [RiderPacer.threshold, RiderPacer(kit: .secondPacer, right: 1.1, ahead: 6.5)]
        #expect(riding.riders.count == 3)
        for (number, expected) in riding.riders.enumerated().dropFirst() {
            let pacer = pacers[number - 1]
            #expect(pacer.kit == kits[expected.kit])
            #expect(RiderPacer.pose(beside: pose) == poses[expected.pose])
            #expect(RiderPacer.sway(beside: pose) == expected.sway)
            #expect(near(pacer.position(time: riding.time, number: number), expected.at))
            #expect(abs(RiderPacer.pedalAngle(beside: RiderMotion.startingPedalAngle, number: number) - expected.pedal) < 0.00006)
        }
    }
}

@Test func dustStartsBehindTheRearWheel() throws {
    let fixture = try reference()
    // The canvas's 70 blocks of dust, before any has flown.
    #expect(fixture.dust.low[1] == RiderModel.dustStart.y && fixture.dust.high[1] == RiderModel.dustStart.y)
    #expect(fixture.dust.low[2] == RiderModel.dustStart.z && fixture.dust.high[2] == RiderModel.dustStart.z)
    #expect(fixture.dust.low[0] >= RiderModel.dustStart.x - RiderModel.dustWidth / 2)
    #expect(fixture.dust.high[0] <= RiderModel.dustStart.x + RiderModel.dustWidth / 2)
    #expect(fixture.dust.high[0] - fixture.dust.low[0] > RiderModel.dustWidth * 0.9)
    // The wheel touches the road straight under its middle, and the lowest cubes of the tyre are on the road.
    for rider in fixture.riders {
        #expect(rider.parts["bike"]?.bounds.first?[1] == RiderModel.rearContact.y)
    }
    #expect(RiderModel.rearContact == SIMD3<Float>(0, Float(RiderModel.rearWheel.y - RiderModel.wheelRadius), Float(RiderModel.rearWheel.z)))
    #expect(RiderModel.dustStart.z > RiderModel.rearContact.z)
}

@Test func theLegsKeepTheirLength() {
    for pose in RiderPose.allCases {
        for step in 0..<72 {
            let pedal = Double(step) * Double.pi / 36
            for side in RiderSide.allCases {
                let leg = RiderMotion.leg(side, pedalAngle: pedal, pose: pose)
                func length(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
                    ((a.y - b.y) * (a.y - b.y) + (a.z - b.z) * (a.z - b.z)).squareRoot()
                }
                #expect(abs(length(leg.hip, leg.knee) - RiderModel.thighLength) < 1e-9)
                #expect(abs(length(leg.knee, leg.ankle) - RiderModel.shinLength) < 1e-9)
                #expect(abs(length(leg.pedal, RiderModel.bottomBracket) - RiderModel.crankLength) < 1e-9)
                // The knee is in front of the line from hip to ankle, never behind it.
                #expect(leg.knee.z < max(leg.hip.z, leg.ankle.z))
            }
        }
    }
}

@Test func theLegsAreHalfATurnApart() {
    let left = RiderMotion.leg(.left, pedalAngle: 0, pose: .seated)
    let right = RiderMotion.leg(.right, pedalAngle: 0, pose: .seated)
    // At 0 the left pedal is at the top and the right at the bottom.
    #expect(abs(left.pedal.y - 0.45) < 1e-12)
    #expect(abs(right.pedal.y - 0.11) < 1e-12)
    // A quarter of a turn on, the left pedal is in front of the axle.
    #expect(RiderMotion.leg(.left, pedalAngle: Double.pi / 2, pose: .seated).pedal.z < RiderModel.bottomBracket.z - 0.16)
    #expect(left.pedal.x < 0 && right.pedal.x > 0)
}

@Test func theBikeLeansAgainstTheRider() {
    let pedal = Double.pi / 2
    #expect(RiderMotion.bodyLean(pedalAngle: pedal, sway: 0.05) == 0.05)
    #expect(abs(RiderMotion.bikeLean(pedalAngle: pedal, sway: 0.05) + 0.04) < 1e-12)
    let placed = RiderMotion.placements(pose: .sprinting, pedalAngle: pedal, wheelAngle: 0)
    // The top of the body goes to the left and the top of the bike to the right.
    #expect((placed[.body]?.y.x ?? 0) < 0)
    #expect((placed[.bike]?.y.x ?? 0) > 0)
    // A pacer that sits while the rider climbs still sways as the rider does.
    let pacer = RiderMotion.placements(pose: .seated, pedalAngle: pedal, wheelAngle: 0, sway: RiderPacer.sway(beside: .climbing))
    #expect(near(pacer[.body]?.x.y ?? 0, Float(sin(0.05))))
}
