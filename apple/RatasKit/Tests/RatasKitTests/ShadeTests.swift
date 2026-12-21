import Foundation
import Testing

@testable import RatasKit

// The shadows of a world, and the blur of speed.

private func furthest(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
    max(abs(a.x - b.x), abs(a.y - b.y), abs(a.z - b.z))
}

private func dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
    a.x * b.x + a.y * b.y + a.z * b.z
}

private func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
    SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}

/// A land is slow to make, so the tests of one theme share it.
private let lake = WorldLand(World(theme: .lake))

// MARK: - The picture a corner in shadow reads from

@Test func aCornerInShadowReadsItsColourWithoutTheSun() {
    let light = World(theme: .lake).look.light
    let colour = SIMD3<Float>(0.4, 0.5, 0.3)
    let swatches = VoxelSwatches(palette: [.zero, colour], jitter: 0, light: light, shadows: true)
    // Four pixels across for each place in the palette: in the sun, in shadow, in shadow, in the sun.
    #expect(swatches.width == 8)
    let up = SIMD3<Float>(0, 1, 0)
    let sunny = light.shown(light.lit(colour, normal: up))
    let shaded = light.shown(light.lit(colour, normal: up, sunlight: 0))
    #expect(shaded.x < sunny.x - 0.1)
    #expect(furthest(swatches.color(at: swatches.place(slot: 1, shade: 1, side: 2, keeps: 1)), sunny) < 0.01)
    #expect(furthest(swatches.color(at: swatches.place(slot: 1, shade: 1, side: 2, keeps: 1, shadow: 1)), shaded) < 0.01)
    let between = swatches.color(at: swatches.place(slot: 1, shade: 1, side: 2, keeps: 1, shadow: 0.5))
    #expect(furthest(between, (sunny + shaded) / 2) < 0.01)
    // A face that looks straight away from the sun has none to lose.
    let away = light.sunDirection.x < 0 ? 0 : 1
    let lit = swatches.color(at: swatches.place(slot: 1, shade: 1, side: away, keeps: 1))
    #expect(furthest(lit, swatches.color(at: swatches.place(slot: 1, shade: 1, side: away, keeps: 1, shadow: 1))) < 0.005)
    // A picture made without shadows has none to show.
    let plain = VoxelSwatches(palette: [.zero, colour], jitter: 0, light: light)
    #expect(plain.width == 2)
    #expect(plain.place(slot: 1, shade: 1, side: 2, keeps: 1, shadow: 1) == plain.place(slot: 1, shade: 1, side: 2, keeps: 1))
}

// Without the sun a face is lit by the sky, the ground and the fill alone. The lake's are worked out
// here by hand from the canvas's numbers: sky #bfe3ff and ground #6f8f5a at 1.55, fill 0.7 from (3, 3, 6).
@Test func aFaceInShadowIsLitByTheSkyAndTheFill() {
    let light = World(theme: .lake).look.light
    let white = SIMD3<Float>(1, 1, 1)
    let shaded = light.lit(white, normal: SIMD3(0, 1, 0), sunlight: 0)
    let sky = VoxelColor(0xbfe3ff).linear * 1.55
    let fill: Float = 0.7 * 3 / (54 as Float).squareRoot()
    #expect(furthest(shaded, (sky + SIMD3(repeating: fill)) / Float.pi) < 1e-4)
    let half = light.lit(white, normal: SIMD3(0, 1, 0), sunlight: 0.5)
    #expect(furthest(half, (shaded + light.lit(white, normal: SIMD3(0, 1, 0))) / 2) < 1e-5)
}

@Test func ARiderUnderATreeIsDrawnWithLessOfTheSun() {
    let light = World(theme: .lake).look.light
    let model = RiderModel(kit: .rider, pose: .seated)
    let sunny = model.pieces(light: light)
    let shaded = model.pieces(light: light, sunlight: 0)
    let body = sunny[.body]?.first
    let dark = shaded[.body]?.first
    #expect(body != nil && dark != nil)
    guard let body, let dark else { return }
    // The same mesh and the same places: only the picture differs.
    #expect(body.places == dark.places)
    // The brightest corner that looks up: the top of the helmet.
    let top = body.mesh.normals.indices.filter { body.mesh.normals[$0].y > 0.5 }.max { body.color($0).x < body.color($1).x } ?? 0
    #expect(body.color(top).x > 0.5 && dark.color(top).x < body.color(top).x - 0.05)
    #expect(RiderModel.sunStep(0) == 0 && RiderModel.sunStep(1) == RiderModel.sunSteps)
    #expect(RiderModel.sunStep(0.49) == 4 && RiderModel.sunStep(7) == 8 && RiderModel.sunStep(-1) == 0)
    // The nearest step, not the one above or below.
    #expect(RiderModel.sunStep(0.3) == 2 && RiderModel.sunStep(0.55) == 4 && RiderModel.sunStep(0.45) == 4)

    // Every piece that takes light is darker out of the sun, the spokes and the cranks too. A
    // disc takes none and stays as it is.
    func brightness(_ piece: WorldPiece) -> Float {
        piece.mesh.positions.indices.reduce(0) { $0 + piece.color($1).x + piece.color($1).y + piece.color($1).z }
    }
    var darker = 0
    var same = 0
    for name in RiderPartName.allCases {
        #expect(sunny[name]?.count == shaded[name]?.count)
        for (piece, other) in zip(sunny[name] ?? [], shaded[name] ?? []) {
            if piece.opacity < 1 {
                #expect(piece.picture == other.picture)
                same += 1
            } else {
                #expect(brightness(other) < brightness(piece) * 0.98)
                darker += 1
            }
        }
    }
    #expect(darker >= 8 && same == 2)
}

@Test func aRidersPicturesAloneAreItsPiecesPictures() {
    let light = World(theme: .dusk).look.light
    for pose in RiderPose.allCases {
        let model = RiderModel(kit: RiderPacer.threshold.kit, pose: pose)
        let open = model.pieces(light: light)
        for sunlight: Float in [0, 0.375, 1] {
            let pieces = model.pieces(light: light, sunlight: sunlight)
            let pictures = model.pictures(light: light, sunlight: sunlight)
            for name in RiderPartName.allCases {
                #expect(pieces[name]?.map(\.picture) == pictures[name])
                // Only the colours change with the sun, not where a corner reads them.
                #expect(pieces[name]?.map(\.places) == open[name]?.map(\.places))
            }
        }
    }
}

// MARK: - Where the sun reaches

@Test func theSunReachesTheOpenAndNotTheFootOfTheWall() {
    // High over everything.
    #expect(lake.sunReaches(SIMD3(0, 100, -10)))
    #expect(lake.sunReaches(SIMD3(-80, 70, -200)))
    // The wall stands from 6.5 to 5.5 m left of the centre line, at least half a metre high all along
    // the loop, and the sun is on the left: the ground just right of it is in its shadow everywhere.
    for along in stride(from: 0.25, to: 384, by: 7.5) {
        #expect(!lake.sunReaches(SIMD3(-5.4, 0.05, -Float(along))))
    }
    // The loop comes round: a place is the same a loop further on.
    for along: Float in [3, 77.25, 200.5, 383] {
        for x: Float in [-3, 0, 2.5] {
            #expect(lake.sunReaches(SIMD3(x, 0.05, -along)) == lake.sunReaches(SIMD3(x, 0.05, -along - 384)))
            #expect(lake.sunReaches(SIMD3(x, 0.05, -along)) == lake.sunReaches(SIMD3(x, 0.05, 384 - along)))
        }
    }
}

@Test(arguments: WorldTheme.allCases) func someOfTheRoadIsInTheSunAndSomeIsNot(theme: WorldTheme) {
    let land = theme == .lake ? lake : WorldLand(World(theme: theme))
    let road = land.roadSun()
    var sunny = 0
    var all = 0
    for along in stride(from: 0.0, to: 384, by: 0.5) {
        for x: Float in [-3, -1.5, 0, 1.5, 3] {
            sunny += road.onRoad(x: x, along: along) > 0.5 ? 1 : 0
            all += 1
        }
    }
    #expect(sunny > all / 20 && sunny < all * 19 / 20)
    // What is read between the places it is known at is what the land says at them.
    for along in [0.0, 12.5, 100, 383.5] {
        for x: Float in [-4.5, -2, 0, 4.5] {
            let asked = land.sunReaches(SIMD3(x, 0, -Float(along)), off: SIMD3(0, 1, 0))
            #expect(road.onRoad(x: x, along: along) == (asked ? 1 : 0))
            #expect(road.onRider(x: x, along: along) == (land.sunReaches(SIMD3(x, WorldRoadSun.riderHeight, -Float(along))) ? 1 : 0))
        }
    }
}

@Test func theRoadsSunIsReadBetweenThePlacesItIsKnownAt() {
    let columns = WorldRoadSun.columns
    let rows = WorldRoadSun.rows
    #expect(columns == 19 && rows == 768)
    // In the sun everywhere but along one line across the road, 10 m along, and at the very start on the left edge.
    var ground = [UInt8](repeating: 1, count: columns * rows)
    for column in 0..<columns { ground[column + 20 * columns] = 0 }
    ground[0] = 0
    let road = WorldRoadSun(ground: ground, rider: [UInt8](repeating: 0, count: columns * rows))
    #expect(road.onRoad(x: 0, along: 10) == 0)
    #expect(abs(road.onRoad(x: 0, along: 10.25) - 0.5) < 1e-5)
    #expect(road.onRoad(x: 0, along: 10.5) == 1)
    #expect(road.onRoad(x: 0, along: 394) == 0)
    #expect(road.onRoad(x: -4.5, along: 0) == 0)
    #expect(abs(road.onRoad(x: -4.25, along: 0) - 0.5) < 1e-5)
    // The end of the loop is next to its start, and beyond the road's edge is the edge.
    #expect(abs(road.onRoad(x: -4.5, along: 383.75) - 0.5) < 1e-4)
    #expect(road.onRoad(x: -9, along: 0) == 0)
    #expect(road.onRider(x: 1, along: 55) == 0)
}

@Test func aKerbBlockShadesTheRoadBesideItAndTheGapDoesNot() {
    // Just right of the left kerb, low enough for a block to hide the sun. A block stands at every
    // 2 m, a metre long, so 1 m on there is a gap.
    var found = 0
    var above = 0
    for along in stride(from: 0.0, to: 384, by: 2) {
        let gap = SIMD3<Float>(-3.4, 0.05, -Float(along) - 1)
        guard lake.sunReaches(gap) else { continue }
        found += 1
        #expect(!lake.sunReaches(SIMD3(-3.4, 0.05, -Float(along))))
        // Higher than the block, the block is not in the way. Something else may be, here and there.
        above += lake.sunReaches(SIMD3(-3.4, 0.4, -Float(along))) ? 1 : 0
    }
    #expect(found > 10 && above > found * 3 / 4)
}

// MARK: - The land with its shadows

@Test func aChunkIsItsGroundAndTheRestWithTheirShadows() {
    let world = lake.world
    let swatches = world.landSwatches
    let pieces = lake.pieces(chunk: 1, swatches: swatches)
    #expect(pieces.count == 4)
    // Nothing is lost or made: the ground and the rest of the middle strip are the strip's faces.
    let plain = world.meshes(chunk: 1)
    #expect(pieces[0].mesh.faces + pieces[1].mesh.faces == plain[0].faces)
    #expect(pieces[2].mesh.faces == plain[1].faces && pieces[3].mesh.faces == plain[2].faces)
    // The ground is one face that looks up for each column of cubes.
    #expect(pieces[0].mesh.faces == 64 * 96)
    #expect(pieces[0].mesh.normals.allSatisfy { $0 == SIMD3(0, 1, 0) })

    let sun = world.look.light.sunDirection
    let offset = WorldLand.offset(chunk: 1)
    #expect(offset == SIMD3(0, 0, -48))
    for piece in pieces.dropFirst() {
        let mesh = piece.mesh
        #expect(mesh.shadows.count == mesh.positions.count)
        #expect(mesh.shadows.allSatisfy { $0 == 0 || $0 == 1 })
        #expect(mesh.shadows.contains(1) && mesh.shadows.contains(0))
        // Every twenty-third corner, asked again one at a time.
        for corner in stride(from: 0, to: mesh.positions.count, by: 23) {
            let normal = mesh.normals[corner]
            let faces = dot(normal, sun) > 0.001
            let reached = lake.sunReaches(mesh.positions[corner] + offset + (normal + sun) * WorldLand.nudge)
            #expect(mesh.shadows[corner] == (faces && !reached ? 1 : 0))
        }
    }
}

@Test func theGroundsPictureHasASquareOfPixelsForEveryCube() {
    let world = lake.world
    let light = world.look.light
    let ground = lake.pieces(chunk: 0, swatches: world.landSwatches)[0]
    let picture = ground.picture
    #expect(picture.width == 64 * 5 && picture.height == 96 * 5 * 2)
    // The lower half is the upper half upside down.
    for (x, y) in [(0, 0), (17, 33), (319, 479), (160, 200)] {
        let upper = (x + y * picture.width) * 4
        let lower = (x + (picture.height - 1 - y) * picture.width) * 4
        #expect(picture.pixels[upper..<(upper + 3)] == picture.pixels[lower..<(lower + 3)])
    }
    let up = SIMD3<Float>(0, 1, 0)
    var inSun = 0
    var inShadow = 0
    for face in stride(from: 0, to: ground.mesh.faces, by: 7) {
        let first = face * 4
        // A face's corners read from the corners of its own square: four pixels apart each way.
        let across = (0..<4).map { ground.places[first + $0].x * Float(picture.width) }
        let down = (0..<4).map { ground.places[first + $0].y * Float(picture.height) }
        #expect(abs((across.max() ?? 0) - (across.min() ?? 0) - 4) < 1e-3)
        #expect(abs((down.max() ?? 0) - (down.min() ?? 0) - 4) < 1e-3)
        #expect((across.min() ?? 0).truncatingRemainder(dividingBy: 5) == 0.5)
        // Each corner is its cube's colour, lit, with the sun where the sun reaches it.
        for corner in first..<(first + 4) {
            let reached = lake.sunReaches(ground.mesh.positions[corner], off: up)
            inSun += reached ? 1 : 0
            inShadow += reached ? 0 : 1
            let own = ground.mesh.colors[corner]
            let lit = light.shown(light.lit(own, normal: up, sunlight: reached ? 1 : 0))
            #expect(furthest(ground.color(corner), lit) < 0.01)
        }
    }
    #expect(inSun > 100 && inShadow > 100)
}

@Test func theKerbBesideAChunkTakesTheLandsShadows() {
    let kerbs = lake.kerbs(chunk: 3)
    #expect(kerbs.zone.count == WorldKerbs.zonePairsInChunk && kerbs.cream.faces == 24 * 6)
    let sun = lake.world.look.light.sunDirection
    let offset = WorldLand.offset(chunk: 3)
    for mesh in kerbs.zone + [kerbs.cream] {
        for corner in mesh.positions.indices {
            let normal = mesh.normals[corner]
            // A block stands a little way into the road, and is lit from the road up.
            var place = mesh.positions[corner]
            place.y = max(place.y, 0)
            let reached = lake.sunReaches(place + offset, off: normal)
            #expect(mesh.shadows[corner] == (dot(normal, sun) > 0.001 && !reached ? 1 : 0))
        }
    }
    // Over the whole loop some of the kerb is in the sun and some is not.
    var shaded = 0
    var sunny = 0
    for chunk in 0..<World.chunkCount {
        let tops = lake.kerbs(chunk: chunk).cream
        for corner in tops.positions.indices where tops.normals[corner].y > 0.5 {
            shaded += tops.shadows[corner] == 1 ? 1 : 0
            sunny += tops.shadows[corner] == 0 ? 1 : 0
        }
    }
    #expect(shaded > 20 && sunny > 20)
}

@Test(arguments: WorldTheme.allCases) func aKerbBlockInTheOpenIsLitDownToTheRoad(theme: WorldTheme) {
    let land = theme == .lake ? lake : WorldLand(World(theme: theme))
    let sun = land.world.look.light.sunDirection
    // The feet of the sides that look at the sun, on blocks whose tops are wholly in the sun.
    var feet = 0
    var dark = 0
    for chunk in 0..<World.chunkCount {
        let kerbs = land.kerbs(chunk: chunk)
        for mesh in kerbs.zone + [kerbs.cream] {
            // A block is a box: six faces of four corners.
            for block in stride(from: 0, to: mesh.positions.count, by: 24) {
                let corners = block..<(block + 24)
                guard corners.allSatisfy({ mesh.normals[$0].y < 0.5 || mesh.shadows[$0] == 0 }) else { continue }
                for corner in corners where mesh.normals[corner].y == 0 && dot(mesh.normals[corner], sun) > 0.001 {
                    guard mesh.positions[corner].y < 0.1 else { continue }
                    feet += 1
                    dark += mesh.shadows[corner] == 1 ? 1 : 0
                }
            }
        }
    }
    #expect(feet > 200)
    // A few stand at the edge of a shadow that reaches their feet and not their tops.
    #expect(dark < feet / 5)
}

// MARK: - The shadows of what moves

@Test(arguments: WorldTheme.allCases) func aThingLaidFlatLiesWhereItsShadowFalls(theme: WorldTheme) {
    let sun = World(theme: theme).look.light.sunDirection
    let flat = ShadowFlattening(sun: sun, thickness: 0.01)
    for p in [SIMD3<Float>(0, 0, 0), SIMD3(0.3, 1.8, -0.4), SIMD3(-0.2, 0.9, 0.7), SIMD3(1, 0, 1), SIMD3(0, 2, 0)] {
        // A point goes along the sun's rays to the road, and keeps a hundredth of its height.
        let fallen = SIMD3(p.x - p.y * sun.x / sun.y, p.y * 0.01, p.z - p.y * sun.z / sun.y)
        #expect(furthest(flat.point(p), fallen) < 1e-4)
    }
    // The two turns are turns: their axes are a unit long, square to each other and right-handed.
    for turn in [flat.outer, flat.inner] {
        #expect(abs(dot(turn.x, turn.x) - 1) < 1e-5 && abs(dot(turn.y, turn.y) - 1) < 1e-5)
        #expect(abs(dot(turn.x, turn.y)) < 1e-5 && furthest(cross(turn.x, turn.y), turn.z) < 1e-5)
    }
    #expect(flat.scale.x > 0 && flat.scale.y > 0 && flat.scale.z == 1)
}

@Test func theSunStraightOverheadOnlySquashes() {
    let flat = ShadowFlattening(sun: SIMD3(0, 1, 0), thickness: 0.02)
    #expect(furthest(flat.point(SIMD3(1, 2, 3)), SIMD3(1, 0.04, 3)) < 1e-6)
}

@Test(arguments: WorldTheme.allCases) func aShadowLaidOnTheRoadIsAsDarkAsTheRoadInShadow(theme: WorldTheme) {
    let world = World(theme: theme)
    let light = world.look.light
    let opacity = world.shadowOpacity
    #expect(opacity > 0.15 && opacity < 0.9)
    // Black at that opacity over each shade of the road in the sun is near that shade in shadow.
    for shade in 0..<3 {
        let road = world.look.palette[Int(WorldMaterial.road.rawValue) + shade].linear
        let sunny = VoxelColor.linear(light.shown(light.lit(road, normal: SIMD3(0, 1, 0))))
        let shaded = VoxelColor.linear(light.shown(light.lit(road, normal: SIMD3(0, 1, 0), sunlight: 0)))
        #expect(furthest(sunny * (1 - opacity), shaded) < 0.04)
    }
}

@Test func aRiderInTheSunThrowsAShadowAndOneInShadowDoesNot() {
    let columns = WorldRoadSun.columns
    let rows = WorldRoadSun.rows
    // The first 100 m of the loop are in the sun and the rest is not.
    var sunny = [UInt8](repeating: 0, count: columns * rows)
    for row in 0..<200 {
        for column in 0..<columns { sunny[column + row * columns] = 1 }
    }
    let road = WorldRoadSun(ground: sunny, rider: sunny)
    let towards = SIMD3<Float>(-0.6, 0.6, 0.5)
    let inSun = WorldMotion(speed: 0, camera: .appleTV, start: 50)
    #expect(inSun.sun(at: .zero, from: road, towards: towards) == (1, 1))
    let inShadow = WorldMotion(speed: 0, camera: .appleTV, start: 200)
    #expect(inShadow.sun(at: .zero, from: road, towards: towards) == (0, 0))
    // Something ahead of the rider is further along the loop: 60 m ahead of 50 m is in the shadow.
    #expect(inSun.sun(at: SIMD3(1, 0, -60), from: road, towards: towards) == (0, 0))
    // On the line between the two, part of the bike is in the sun.
    let onTheLine = WorldMotion(speed: 0, camera: .appleTV, start: 99.5)
    let between = onTheLine.sun(at: .zero, from: road, towards: towards).rider
    #expect(between > 0.1 && between < 0.9)
}

@Test func aShadowFallsAwayFromTheSunAndAheadIsFurtherAlong() {
    let columns = WorldRoadSun.columns
    let rows = WorldRoadSun.rows
    // A road that tells the ground from the rider, the right from the left and ahead from behind:
    // the ground is in the sun only right of the middle from 40 to 60 m along, and a rider is in
    // the sun everywhere but there.
    var ground = [UInt8](repeating: 0, count: columns * rows)
    var rider = [UInt8](repeating: 1, count: columns * rows)
    for row in 80..<120 {
        for column in 0..<columns where Float(column) * WorldRoadSun.step - WorldRoadSun.reach > 0.5 {
            ground[column + row * columns] = 1
            rider[column + row * columns] = 0
        }
    }
    let road = WorldRoadSun(ground: ground, rider: rider)
    let motion = WorldMotion(speed: 0, camera: .appleTV, start: 30)
    // The sun is on the left and behind, so a shadow falls 1.1 m to the right and 0.9 m ahead.
    let towards = SIMD3<Float>(-0.6, 0.6, 0.5)
    // 20 m ahead is 50 m along: the rider on the middle line is lit, and its shadow is on lit ground.
    #expect(motion.sun(at: SIMD3(0, 0, -20), from: road, towards: towards) == (1, 1))
    // 20 m behind is 10 m along, where no ground is in the sun.
    #expect(motion.sun(at: SIMD3(0, 0, 20), from: road, towards: towards) == (1, 0))
    // 2 m to the right the rider is in the patch where a rider is not lit.
    #expect(motion.sun(at: SIMD3(2, 0, -20), from: road, towards: towards) == (0, 1))
    // 2 m to the left the shadow falls left of the lit ground.
    #expect(motion.sun(at: SIMD3(-2, 0, -20), from: road, towards: towards) == (1, 0))
    // 8 m ahead is 38 m along. The shadow reaches the lit ground only when the sun is low
    // enough to throw it 2.75 m on.
    #expect(motion.sun(at: SIMD3(0, 0, -8), from: road, towards: towards).shadow == 0)
    #expect(motion.sun(at: SIMD3(0, 0, -8), from: road, towards: SIMD3(-0.6, 0.2, 0.5)).shadow == 1)
}

@Test func theArchsShadowLiesOnTheRoadBehindTheArchFromTheSun() {
    let sun = lake.world.look.light.sunDirection
    let road = lake.roadSun()
    // Somewhere the road is in the sun between its kerbs for a few metres on.
    let along = stride(from: 0.0, to: 384, by: 1).first { at in
        stride(from: at, through: at + 9, by: 0.5).allSatisfy { z in
            stride(from: Float(-3), through: 3, by: 0.5).allSatisfy { road.onRoad(x: $0, along: z) == 1 }
        }
    }
    #expect(along != nil)
    guard let along else { return }
    let shadow = lake.archShadow(at: along)
    #expect(shadow.faces > 20)
    var area: Float = 0
    for face in 0..<shadow.faces {
        let corners = (0..<4).map { shadow.positions[face * 4 + $0] }
        #expect(corners.allSatisfy { $0.y == 0 && abs($0.x) <= 4.5 })
        let (x0, x1) = (corners.map(\.x).min() ?? 0, corners.map(\.x).max() ?? 0)
        let (z0, z1) = (corners.map(\.z).min() ?? 0, corners.map(\.z).max() ?? 0)
        #expect(abs(z1 - z0 - 0.125) < 1e-5)
        area += (x1 - x0) * (z1 - z0)
        // The middle of the square's near end looks at the sun through a pillar or the bar.
        let from = SIMD3((x0 + x0 + 0.125) / 2, 0, (z0 + z1) / 2)
        func through(_ height: Float) -> SIMD3<Float> { from + sun * (height / sun.y) }
        // Looked for a little wide of them, for a square whose light only clips a corner.
        let bar = stride(from: Float(5.45), through: 7.05, by: 0.01).contains { height in
            let p = through(height)
            return abs(p.x) <= 5.55 && abs(p.z) <= 0.55
        }
        let pillar = stride(from: Float(0), through: 7.05, by: 0.01).contains { height in
            let p = through(height)
            return abs(p.x) >= 4.45 && abs(p.x) <= 5.55 && abs(p.z) <= 0.55
        }
        #expect(bar || pillar)
    }
    // The bar is 1.5 m high and a metre deep, and its shadow crosses the whole road: a few square metres.
    #expect(area > 4 && area < 40)

    // Square by square: one is dark where its light goes through a pillar or the bar and the land
    // does not already shade the road. The arch is two pillars a metre square, 7 m high and 9 m
    // apart inside, and a bar across the top 1.5 m deep.
    let boxes: [(SIMD3<Float>, SIMD3<Float>)] = [
        (SIMD3(-5.5, 0, -0.5), SIMD3(-4.5, 7, 0.5)), (SIMD3(4.5, 0, -0.5), SIMD3(5.5, 7, 0.5)),
        (SIMD3(-5.5, 5.5, -0.5), SIMD3(5.5, 7, 0.5)),
    ]
    func throughTheArch(_ from: SIMD3<Float>) -> Bool {
        boxes.contains { low, high in
            var enters: Float = 0
            var leaves = Float.infinity
            for axis in 0..<3 {
                let a = (low[axis] - from[axis]) / sun[axis]
                let b = (high[axis] - from[axis]) / sun[axis]
                enters = max(enters, min(a, b))
                leaves = min(leaves, max(a, b))
            }
            return enters < leaves
        }
    }
    var expected = 0
    var landsOwn = 0
    for row in -160..<160 {
        for column in 0..<72 {
            let x = -4.5 + (Float(column) + 0.5) * 0.125
            let z = (Float(row) + 0.5) * 0.125
            guard throughTheArch(SIMD3(x, WorldLand.nudge, z)) else { continue }
            if lake.sunReaches(SIMD3(x, 0, z - Float(along)), off: SIMD3(0, 1, 0)) {
                expected += 1
            } else {
                landsOwn += 1
            }
        }
    }
    // Some of what the arch would shade here is in the land's shadow already, and is left out.
    #expect(landsOwn > 20)
    let squares = Int((area / (0.125 * 0.125)).rounded())
    #expect(abs(squares - expected) <= 3)
}

// MARK: - The blur of speed

// The canvas's shader, worked through by hand for a camera that looks straight down the road with a
// view 50 degrees high on a picture 16 by 9.
@Test func aPointSmearsByHowNearItIsAndHowFarFromTheMiddle() {
    let focal: Float = 2.1445069
    let aspect: Float = 16 / 9
    #expect(abs(WorldBlur.travel(speed: 36) - 0.3) < 1e-6)
    let travel = WorldBlur.travel(speed: 36, right: SIMD3(1, 0, 0), up: SIMD3(0, 1, 0), back: SIMD3(0, 0, 1))
    #expect(furthest(travel, SIMD3(0, 0, 0.3)) < 1e-6)
    // A camera that looks down -x has the world's z to its left.
    let sideways = WorldBlur.travel(speed: 36, right: SIMD3(0, 0, -1), up: SIMD3(0, 1, 0), back: SIMD3(1, 0, 0))
    #expect(furthest(sideways, SIMD3(-0.3, 0, 0)) < 1e-6)
    // The ride's own camera looks left and down. A point 0.3 m on in the world is then that
    // much on as the camera sees it: to its left, down, and towards it.
    let motion = WorldMotion(speed: 36, camera: .appleTV)
    let eye = motion.eye
    let ahead = motion.target - eye
    let forward = ahead / dot(ahead, ahead).squareRoot()
    let level = cross(forward, SIMD3(0, 1, 0))
    let right = level / dot(level, level).squareRoot()
    let up = cross(right, forward)
    func seen(_ point: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3(dot(point - eye, right), dot(point - eye, up), dot(point - eye, -forward))
    }
    let turned = WorldBlur.travel(speed: 36, right: right, up: up, back: -forward)
    let point = SIMD3<Float>(-3, 0.5, -12)
    #expect(furthest(turned, seen(point + SIMD3(0, 0, 0.3)) - seen(point)) < 1e-5)
    #expect(turned.x < -0.03 && turned.y < -0.03 && turned.z > 0.2)

    // 2 m right, 1 m down and 5 m ahead.
    let step = WorldBlur.smear(of: SIMD3(2, -1, -5), travel: travel, focal: focal, aspect: aspect)
    #expect(abs(step.x - 0.0153994) < 1e-5 && abs(step.y - 0.0136883) < 1e-5)
    // Straight ahead nothing moves across the picture, and far away hardly anything does.
    #expect(WorldBlur.smear(of: SIMD3(0, 0, -5), travel: travel, focal: focal, aspect: aspect) == .zero)
    let far = WorldBlur.smear(of: SIMD3(40, 10, -1200), travel: travel, focal: focal, aspect: aspect)
    #expect(abs(far.x) < 1e-4 && abs(far.y) < 1e-4)
    // Very near, the smear is cut to 0.11 of the picture and keeps its direction.
    let near = WorldBlur.smear(of: SIMD3(3, -1.5, -2), travel: travel, focal: focal, aspect: aspect)
    #expect(abs(near.x - 0.0822150) < 1e-5 && abs(near.y - 0.0730800) < 1e-5)
    // What would come within 0.2 m of the camera is left alone, and so is a rider who stands still.
    #expect(WorldBlur.smear(of: SIMD3(0.1, -0.1, -0.4), travel: travel, focal: focal, aspect: aspect) == .zero)
    #expect(WorldBlur.smear(of: SIMD3(2, -1, -5), travel: .zero, focal: focal, aspect: aspect) == .zero)
}

@Test func theBlurIsReadEvenlyEitherSideOfThePoint() {
    #expect(WorldBlur.samples == 14 && WorldBlur.shutter == 0.03 && WorldBlur.longest == 0.11)
    #expect(abs(WorldBlur.jitter(x: 0, y: 0) - 0.9324913) < 1e-3)
    #expect(abs(WorldBlur.jitter(x: 10, y: 3) - 0.4174326) < 1e-3)
    #expect(WorldBlur.share(sample: 0, jitter: 0) == -0.5)
    #expect(abs(WorldBlur.share(sample: 13, jitter: 0.999) - 0.5) < 1e-3)
    let all = (0..<WorldBlur.samples).map { WorldBlur.share(sample: $0, jitter: 0.5) }
    #expect(abs(all.reduce(0, +)) < 1e-5)
    // The corners of the picture keep three quarters of their light and the middle keeps all of it.
    #expect(WorldBlur.light(at: SIMD2(0.5, 0.5)) == 1)
    #expect(WorldBlur.light(at: SIMD2(0, 0)) == 0.75 && WorldBlur.light(at: SIMD2(1, 1)) == 0.75)
    #expect(abs(WorldBlur.light(at: SIMD2(0.5, 0)) - 0.875) < 1e-6)
}

@Test func aRiderStaysInTheRoomThatIsKeptSharp() {
    var low = SIMD3<Float>(repeating: .infinity)
    var high = -low
    for pose in RiderPose.allCases {
        let model = RiderModel(kit: .rider, pose: pose)
        let pieces = model.pieces(light: World(theme: .lake).look.light)
        for turn in stride(from: 0.0, to: 2 * Double.pi, by: Double.pi / 12) {
            let placements = RiderMotion.placements(pose: pose, pedalAngle: turn, wheelAngle: turn * 3)
            for (name, placement) in placements {
                for piece in pieces[name] ?? [] {
                    for position in piece.mesh.positions {
                        let p = placement.point(position)
                        low = SIMD3(min(low.x, p.x), min(low.y, p.y), min(low.z, p.z))
                        high = SIMD3(max(high.x, p.x), max(high.y, p.y), max(high.z, p.z))
                        // The tyres stand on the road, a hair into it.
                        #expect(WorldBlur.isInRoom(SIMD3(p.x, max(p.y, 0), p.z), of: .zero))
                    }
                }
            }
        }
    }
    // The room is not much bigger than the rider.
    let room = WorldBlur.riderRoom
    #expect(high.x > room.side - 0.4 && high.y > room.high - 0.4 && high.z > room.along - 0.4 && low.z < 0.4 - room.along)
    #expect(low.y >= -0.01 && !WorldBlur.isInRoom(SIMD3(0, 0.01, 0), of: .zero))
    // The foot of a tyre is kept, and the shadow beside it and the road between the wheels are not.
    #expect(WorldBlur.isInRoom(SIMD3(0.02, 0.01, 0.5), of: .zero) && WorldBlur.isInRoom(SIMD3(0, 0.02, -0.7), of: .zero))
    #expect(!WorldBlur.isInRoom(SIMD3(0.3, 0.02, 0.44), of: .zero) && !WorldBlur.isInRoom(SIMD3(0, 0.02, 0.7), of: .zero))
    // A rider's shadow, laid flat a centimetre over the road, is under the room.
    let flat = ShadowFlattening(sun: World(theme: .dusk).look.light.sunDirection)
    #expect(flat.point(SIMD3(0, high.y, 0)).y + 0.01 < room.low)
    #expect(WorldBlur.isInRoom(SIMD3(-1.5, 1, 0.3), of: SIMD3(-1.6, 0, 0)) && !WorldBlur.isInRoom(SIMD3(0, 1, 0), of: SIMD3(-1.6, 0, 0)))
}

@Test func onlyTheSkyIsTooFarToSmear() {
    // The camera is never more than a few metres from the rider.
    for world in WorldTheme.allCases.map({ World(theme: $0) }) {
        for piece in [world.mountainPiece(), world.cloudPiece()] {
            let furthestOff = piece.mesh.positions.map { dot($0, $0).squareRoot() }.max() ?? 0
            #expect(furthestOff + 20 + abs(World.cloudDrift(time: 3600)) < WorldBlur.farthest)
        }
    }
    #expect(WorldBlur.farthest < WorldSky.radius)
}

// MARK: - The land's shadows against the cubes themselves

/// Whether a cube of the land is at a place, asked of the grids and not of what works the shadows out.
private func cubeStands(_ land: WorldLand, at place: SIMD3<Float>) -> Bool {
    guard abs(place.x) < 84 else { return false }
    let strip = WorldStrip(x: place.x)
    let along = -Double(place.z)
    let round = along - (along / World.loop).rounded(.down) * World.loop
    let chunk = min(World.chunkCount - 1, Int(round / Double(World.chunkLength)))
    // A chunk's own start is at z = 0.
    let own = SIMD3(place.x, place.y, -Float(round - Double(chunk) * Double(World.chunkLength)))
    let cell = (own - strip.origin) / strip.cubeSize
    let (x, y, z) = (Int(cell.x.rounded(.down)), Int(cell.y.rounded(.down)), Int(cell.z.rounded(.down)))
    let grid = land.grid(chunk: chunk, strip: strip)
    guard x >= 1, x < grid.nx - 1, y >= 0, y < grid.ny, z >= 1, z < grid.nz - 1 else { return false }
    return grid[x, y, z] != 0
}

@Test func theSunIsHiddenByTheCubesInItsWayAndByNothingElse() {
    let sun = lake.world.look.light.sunDirection
    // Places a little over the land, all round the loop and right across it.
    var seed: UInt64 = 20_261_221
    func random() -> Float {
        seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Float(seed >> 40) / Float(1 << 24)
    }
    var all = 0
    var agreed = 0
    // Places in the sun, and places whose first cube in the way is far off, or far to either side.
    var open = (all: 0, agreed: 0)
    var far = (all: 0, agreed: 0)
    var left = (all: 0, agreed: 0)
    var right = (all: 0, agreed: 0)
    while all < 2400 {
        let x = -80 + random() * 160
        let z = -random() * 384
        var height: Float = 59.75
        while height > -24, !cubeStands(lake, at: SIMD3(x, height, z)) { height -= 0.5 }
        // A cube found from half a metre up may reach a little higher than where it was found.
        let from = SIMD3(x, height + 0.8 + random() * 0.7, z)
        guard !cubeStands(lake, at: from) else { continue }
        // The sun is looked for as far as it stands from the place, in steps much smaller than a cube.
        let reach = Float(WorldLand.sunDistance) - (from.x * sun.x + from.y * sun.y)
        var hit: SIMD3<Float>?
        var hitAfter: Float = 0
        for step in 0...Int(reach / 0.1) {
            let at = from + sun * (Float(step) * 0.1)
            if at.y > 60 || abs(at.x) >= 84 { break }
            if cubeStands(lake, at: at) {
                hit = at
                hitAfter = Float(step) * 0.1
                break
            }
        }
        let reaches = lake.sunReaches(from)
        let agrees = reaches == (hit == nil)
        all += 1
        agreed += agrees ? 1 : 0
        func count(_ kind: inout (all: Int, agreed: Int)) {
            kind.all += 1
            kind.agreed += agrees ? 1 : 0
        }
        if let hit {
            if hitAfter > 21 { count(&far) }
            if hit.x < -16 { count(&left) }
            if hit.x >= 16 { count(&right) }
        } else {
            count(&open)
        }
    }
    // The two only part where the light grazes the edge of a cube.
    #expect(agreed >= all * 98 / 100)
    #expect(open.all > 100 && open.agreed >= open.all * 97 / 100)
    #expect(far.all >= 15 && far.agreed >= far.all * 9 / 10)
    #expect(left.all >= 40 && left.agreed >= left.all * 9 / 10)
    #expect(right.all >= 15 && right.agreed >= right.all * 9 / 10)
}

@Test func aShadowsEdgeIsDrawnInsideACubesSquare() {
    let world = lake.world
    let light = world.look.light
    let chunk = 5
    let offset = WorldLand.offset(chunk: chunk)
    let ground = lake.pieces(chunk: chunk, swatches: world.landSwatches)[0]
    let picture = ground.picture
    let up = SIMD3<Float>(0, 1, 0)
    var crossed = 0
    var worst: Float = 0
    for face in 0..<ground.mesh.faces {
        let first = face * 4
        // A square whose corners are equally dark where cubes meet is of two colours at most.
        guard Set((0..<4).map { ground.mesh.occlusion[first + $0] }).count == 1 else { continue }
        var low = ground.mesh.positions[first]
        var across = Float.infinity
        var down = Float.infinity
        for corner in first..<(first + 4) {
            low.x = min(low.x, ground.mesh.positions[corner].x)
            low.z = min(low.z, ground.mesh.positions[corner].z)
            across = min(across, ground.places[corner].x * Float(picture.width))
            down = min(down, ground.places[corner].y * Float(picture.height))
        }
        // The sun at each of the square's 25 pixels, an eighth of a metre apart.
        var sunny: [Bool] = []
        for b in 0..<5 {
            for a in 0..<5 {
                let place = low + SIMD3(Float(a) / 4 * 0.5, 0, Float(b) / 4 * 0.5) + offset
                sunny.append(lake.sunReaches(place, off: up))
            }
        }
        // Only a square the edge of a shadow crosses, by its corners, edges and middle, is asked pixel by pixel.
        let nine = [0, 2, 4].flatMap { b in [0, 2, 4].map { a in sunny[a + b * 5] } }
        guard Set(nine).count == 2 else { continue }
        crossed += 1
        let own = ground.mesh.colors[first]
        for b in 0..<5 {
            for a in 0..<5 {
                let pixel = (Int(across) + a + (Int(down) + b) * picture.width) * 4
                let shown = SIMD3(
                    Float(picture.pixels[pixel]), Float(picture.pixels[pixel + 1]), Float(picture.pixels[pixel + 2])) / 255
                let lit = light.shown(light.lit(own, normal: up, sunlight: sunny[a + b * 5] ? 1 : 0))
                worst = max(worst, furthest(shown, lit))
            }
        }
    }
    #expect(crossed > 100)
    #expect(worst < 0.01)
}
