import Foundation
import Testing

@testable import RatasKit

// What a renderer is handed: the picture of a mesh's colours, the sky, the pieces of a world and its motion.

private func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
    SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}

private func dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
    a.x * b.x + a.y * b.y + a.z * b.z
}

private func furthest(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
    max(abs(a.x - b.x), abs(a.y - b.y), abs(a.z - b.z))
}

/// Whether every triangle of a mesh is wound so that its front is where its corners say they face.
private func facesOutwards(_ mesh: VoxelMesh) -> Bool {
    stride(from: 0, to: mesh.indices.count, by: 3).allSatisfy { at in
        let (a, b, c) = (Int(mesh.indices[at]), Int(mesh.indices[at + 1]), Int(mesh.indices[at + 2]))
        let front = cross(mesh.positions[b] - mesh.positions[a], mesh.positions[c] - mesh.positions[a])
        return dot(front, mesh.normals[a]) > 0
    }
}

@Test func aCornerInTheOpenReadsItsLitColourFromThePicture() {
    let world = World(theme: .lake)
    let light = world.look.light
    let piece = world.land(chunk: 0, swatches: world.landSwatches)[0]
    var worst: Float = 0
    for corner in piece.mesh.positions.indices where piece.mesh.occlusion[corner] == 3 {
        let lit = light.shown(light.lit(piece.mesh.colors[corner], normal: piece.mesh.normals[corner]))
        worst = max(worst, furthest(piece.color(corner), lit))
    }
    // The picture has sixteen shades of each colour and a byte a channel, so a corner is a little off.
    #expect(worst < 0.015)
}

@Test func aCornerAgainstOtherCubesReadsADarkerColourCloseToItsOwn() {
    let world = World(theme: .dusk)
    let light = world.look.light
    let piece = world.land(chunk: 3, swatches: world.landSwatches)[1]
    var worst: Float = 0
    var darker = 0
    for corner in piece.mesh.positions.indices where piece.mesh.occlusion[corner] < 3 {
        let lit = light.shown(light.lit(piece.mesh.colors[corner], normal: piece.mesh.normals[corner]))
        worst = max(worst, furthest(piece.color(corner), lit))
        darker += 1
    }
    #expect(darker > 1000)
    // Between the open and the darkest the picture is a straight line where the tone curve is not.
    #expect(worst < 0.05)
}

@Test func thePictureOfColoursIsTheSameUpsideDown() {
    let world = World(theme: .alpine)
    let swatches = world.landSwatches
    #expect(swatches.width == world.look.palette.count * 16)
    #expect(swatches.height == 48)
    for y in 0..<swatches.height / 2 {
        let top = swatches.pixels[(y * swatches.width * 4)..<((y + 1) * swatches.width * 4)]
        let bottom = swatches.pixels[((swatches.height - 1 - y) * swatches.width * 4)..<((swatches.height - y) * swatches.width * 4)]
        #expect(Array(top) == Array(bottom))
    }
}

@Test func aTurnedFaceReadsAsTheNearestWayOfLooking() {
    let light = World(theme: .lake).look.light
    let swatches = VoxelSwatches(palette: [.zero, SIMD3(0.5, 0.5, 0.5)], jitter: 0, light: light)
    var mesh = voxelBox(size: SIMD3(1, 1, 1), centre: .zero, color: SIMD3(0.5, 0.5, 0.5))
    let upright = swatches.places(of: mesh)
    // Lean every face a little about z.
    let (s, c) = (Float(0.2).squareRoot() * 0.5, Float(1))
    mesh.normals = mesh.normals.map { SIMD3($0.x * c - $0.y * s, $0.x * s + $0.y * c, $0.z) }
    #expect(swatches.places(of: mesh) == upright)
}

@Test func aBoxAndADiscFaceOutwards() {
    #expect(facesOutwards(voxelBox(size: SIMD3(0.5, 0.36, 1), centre: SIMD3(1, 2, 3), color: .zero)))
    let model = RiderModel()
    let pieces = model.pieces(light: World(theme: .lake).look.light)
    #expect(Set(pieces.keys) == Set(RiderPartName.allCases))
    for name in RiderPartName.allCases {
        for piece in pieces[name] ?? [] {
            #expect(facesOutwards(piece.mesh), "\(name)")
        }
    }
    // A wheel is its spokes and then its disc, which lets the road through.
    #expect(pieces[.rearWheel]?.map(\.opacity) == [1, RiderKit.discOpacity])
    #expect(pieces[.rearWheel]?[0].mesh.faces == 8 * 6)
    #expect(pieces[.leftCrank]?.count == 1)
}

@Test(arguments: WorldTheme.allCases) func theLandFacesOutwards(theme: WorldTheme) {
    let world = World(theme: theme)
    #expect(facesOutwards(world.mesh(chunk: 2, strip: .centre)))
    #expect(facesOutwards(WorldArch.mesh()))
    #expect(facesOutwards(world.waterPiece().mesh))
}

@Test func theKerbInAZonesColourGlowsWithIt() {
    let light = World(theme: .lake).look.light
    let zone = PowerZone.four.worldColor
    let piece = WorldKerbs.zonePiece(zone: zone, light: light)
    #expect(piece.mesh.faces == 12)
    let top = piece.mesh.normals.firstIndex(of: SIMD3(0, 1, 0)) ?? 0
    // The marker's green is 0.3, so the block is the zone's colour times 1, and gives off 0.45 of it.
    let lit = light.shown(light.lit(zone.linear, normal: SIMD3(0, 1, 0), glow: zone.linear * 0.45))
    #expect(furthest(piece.color(top), lit) < 0.01)
    // Cream stays cream whatever the zone.
    let cream = WorldKerbs.creamPiece(light: light)
    #expect(cream.mesh.faces == 192 * 6)
    let creamTop = cream.mesh.normals.firstIndex(of: SIMD3(0, 1, 0)) ?? 0
    #expect(furthest(cream.color(creamTop), light.shown(light.lit(WorldLook.cream.linear, normal: SIMD3(0, 1, 0)))) < 0.01)
}

@Test func thePairsInTheZonesColourAreEveryOtherPairOfTheKerb() {
    #expect(WorldKerbs.zonePairs == 96)
    for pair in 0..<WorldKerbs.zonePairs {
        let (left, right) = (WorldKerbs.kerb(pair * 4), WorldKerbs.kerb(pair * 4 + 1))
        #expect(left.zone && right.zone)
        #expect(left.centre.z == WorldKerbs.zonePairZ(pair) && right.centre.z == WorldKerbs.zonePairZ(pair))
        #expect(!WorldKerbs.kerb(pair * 4 + 2).zone)
    }
    let piece = WorldKerbs.zonePiece(zone: PowerZone.one.worldColor, light: World(theme: .lake).look.light)
    #expect(Set(piece.mesh.positions.map(\.x)) == [-4, -3.5, 3.5, 4])
    #expect(Set(piece.mesh.positions.map(\.z)) == [-0.5, 0.5])
}

@Test(arguments: WorldTheme.allCases) func theSkyRunsFromTheHorizonsColourToTheZeniths(theme: WorldTheme) {
    let look = World(theme: theme).look
    let sky = WorldSky(look: look)
    let light = look.light
    for height: Float in [-0.2, 0, 0.04, 0.1, 0.3, 0.6, 1] {
        let read = sky.color(at: WorldSky.place(height: height, rows: sky.height / 2))
        #expect(furthest(read, light.shown(look.skyColor(height: height))) < 0.02, "\(height)")
    }
    // Straight up is the zenith's colour, dimmed as the canvas dims it.
    #expect(furthest(look.skyColor(height: 1), look.sky[0].linear * 0.84) < 1e-6)
    // The picture is the same upside down.
    for row in 0..<sky.height / 2 {
        #expect(sky.pixels[(row * 4)..<(row * 4 + 4)] == sky.pixels[((sky.height - 1 - row) * 4)..<((sky.height - row) * 4)])
    }
}

@Test func theSkysDomeFacesInwards() {
    let sky = WorldSky(look: World(theme: .lake).look)
    for at in stride(from: 0, to: sky.indices.count, by: 3) {
        let (a, b, c) = (sky.positions[Int(sky.indices[at])], sky.positions[Int(sky.indices[at + 1])], sky.positions[Int(sky.indices[at + 2])])
        let front = cross(b - a, c - a)
        // A triangle at the very top has two corners in one place and no front.
        if dot(front, front) > 1e-12 { #expect(dot(front, a + b + c) < 0) }
    }
    #expect(sky.positions.allSatisfy { abs(dot($0, $0) - 1) < 1e-5 })
    #expect(sky.positions.map(\.y).min() == WorldSky.lowest)
}

@Test func theWorldMovesAtTheSpeedThatIsDrawn() {
    var motion = WorldMotion(speed: 36, camera: .appleTV)
    #expect(motion.distance == World.rideStart)
    for _ in 0..<100 { motion.advance(by: 0.01, speed: 36, cadence: 90, camera: .appleTV) }
    #expect(abs(motion.distance - (World.rideStart + 10)) < 1e-9)
    #expect(abs(motion.time - 1) < 1e-9)
    #expect(abs(motion.pedalAngle - (RiderMotion.startingPedalAngle + 1.5 * 2 * Double.pi)) < 1e-9)
    #expect(abs(motion.wheelAngle - 10 / 0.345) < 1e-9)
    // The kerb is moved along by what is left of the distance over 4 m: from 31 m, 10 m on, that is 1 m.
    var kerb = WorldMotion(speed: 36, camera: .appleTV, start: 31)
    for _ in 0..<100 { kerb.advance(by: 0.01, speed: 36, cadence: 90, camera: .appleTV) }
    #expect(abs(kerb.kerbOffset - 1) < 1e-5)
}

// Numbers worked out apart from the Swift, from the canvas's own shaders written again for Node.
@Test func theLightIsTheCanvass() {
    let look = World(theme: .lake).look
    let light = look.light
    let up = SIMD3<Float>(0, 1, 0)
    #expect(furthest(WorldLight.filmic(SIMD3(1, 1, 1)), SIMD3(0.7634, 0.7634, 0.7634)) < 1e-3)
    #expect(furthest(WorldLight.filmic(SIMD3(1, 0.5, 0.25)), SIMD3(0.7893, 0.5692, 0.3642)) < 1e-3)
    #expect(furthest(light.lit(VoxelColor(0x4A5563).linear, normal: up), SIMD3(0.06676, 0.09232, 0.12172)) < 1e-4)
    #expect(furthest(light.lit(SIMD3(1, 1, 1), normal: SIMD3(-1, 0, 0)), SIMD3(0.89576, 0.89163, 0.72617)) < 1e-4)
    #expect(furthest(light.lit(SIMD3(1, 1, 1), normal: SIMD3(0, -1, 0)), SIMD3(0.07843, 0.13552, 0.05044)) < 1e-4)
    #expect(furthest(light.shown(light.lit(VoxelColor(0x4A5563).linear, normal: up)), SIMD3(0.2536, 0.3187, 0.3817)) < 1e-3)
    #expect(furthest(look.skyColor(height: 0), SIMD3(0.33, 0.56493, 0.62659)) < 1e-4)
    #expect(furthest(look.skyColor(height: 0.1), SIMD3(0.22691, 0.49541, 0.63603)) < 1e-4)
    #expect(furthest(look.skyColor(height: 0.3), SIMD3(0.03978, 0.25556, 0.51742)) < 1e-4)
}

@Test func aLongWaitBetweenPicturesIsCutShort() {
    var motion = WorldMotion(speed: 36, camera: .appleTV)
    motion.advance(by: 3, speed: 36, cadence: 90, camera: .appleTV)
    #expect(motion.time == WorldMotion.longestStep)
}

@Test func aPausedRideSlowsToAStop() {
    var ride = DemoRide()
    var motion = WorldMotion(speed: ride.state.speed, camera: .close)
    ride.pause(true)
    for _ in 0..<200 { motion.advance(by: 0.05, ride: ride.state, camera: .close) }
    #expect(motion.speed < 0.01)
    let stopped = motion.pedalAngle
    motion.advance(by: 0.05, ride: ride.state, camera: .close)
    #expect(motion.pedalAngle == stopped)
}

@Test func theCameraGlidesToAnotherViewAndSpeedBringsItIn() {
    var motion = WorldMotion(speed: 20, camera: .close)
    motion.advance(by: 0.05, speed: 20, cadence: 90, camera: .high)
    #expect(motion.camera.up > RideCamera.close.up && motion.camera.up < RideCamera.high.up)
    for _ in 0..<200 { motion.advance(by: 0.05, speed: 20, cadence: 90, camera: .high) }
    #expect(abs(motion.camera.up - RideCamera.high.up) < 1e-3)
    #expect(motion.eye == motion.camera.position)

    var fast = WorldMotion(speed: 60, camera: .appleTV)
    fast.advance(by: 0, speed: 60, cadence: 110, camera: .appleTV)
    #expect(fast.view.fieldOfView == RideCamera.appleTV.fieldOfView + RideCamera.widening)
    #expect(fast.eye.z == RideCamera.appleTV.back - RideCamera.closing)

    // At speed the camera trembles by up to 1.2 cm, sideways and up and down.
    fast.advance(by: 0.05, speed: 60, cadence: 110, camera: .appleTV)
    #expect(abs((fast.eye.x - fast.view.position.x) - Float(sin(0.05 * 23) * 0.012)) < 1e-6)
    #expect(abs((fast.eye.y - fast.view.position.y) - Float(sin(0.05 * 31) * 0.012)) < 1e-6)
    #expect(fast.eye.z == fast.view.position.z)
}

@Test func anArchLeadsToWhatTheRideSaysComesNext() {
    var ride = DemoRide(elapsed: 2086)
    var motion = WorldMotion(speed: ride.state.speed, camera: .appleTV)
    motion.follow(ride.state)
    #expect(motion.archZone == .one)
    // Pressed harder until the recovery to come is in another zone.
    for _ in 0..<6 { ride.changeIntensity(up: true) }
    motion.follow(ride.state)
    #expect(motion.archZone == ride.state.nextZone)
    // Skipped into the next step with the arch still ahead: it leads to the zone the ride is in.
    ride.skip()
    motion.follow(ride.state)
    #expect(motion.arch != nil)
    #expect(motion.archZone == ride.state.zone)
}

@Test func aRiderWhoIsNearlyStoppedGetsNoArchYet() {
    var state = DemoRide(elapsed: 2086).state
    #expect(state.archAhead != nil)
    state.speed = 3
    #expect(state.archAhead == nil)
    var motion = WorldMotion(speed: 3, camera: .appleTV)
    motion.follow(state)
    #expect(motion.arch == nil)
    // Riding again, with time still left, it is stood.
    state.speed = 36
    motion.follow(state)
    #expect(motion.arch != nil)
}

@Test func theArchStandsOnceForAStepAndTheKerbBeyondItShowsTheZoneToCome() {
    // 14 seconds before the second threshold step ends.
    var ride = DemoRide(elapsed: 2086)
    var motion = WorldMotion(speed: ride.state.speed, camera: .appleTV)
    motion.follow(ride.state)
    let ahead = ride.state.archAhead ?? 0
    #expect(ahead > 0)
    #expect(motion.arch == World.rideStart + ahead)
    #expect(motion.archZone == ride.state.nextZone)
    #expect(motion.archZ == Float(-ahead))

    // The arch stays where it was stood, although the ride says a new distance every second.
    let stood = motion.arch
    ride.tick()
    for _ in 0..<20 { motion.advance(by: 0.05, ride: ride.state, camera: .appleTV) }
    #expect(motion.arch == stood)

    // Pairs of the kerb beyond the arch show the zone to come, and nearer ones do not.
    let shows = (0..<WorldKerbs.zonePairs).map { motion.zonePair($0) }
    #expect(shows.contains { $0.next } && shows.contains { !$0.next })
    #expect(shows.allSatisfy { $0.next == ($0.z < (motion.archPlace ?? 0)) })

    // Into the next step and past the arch, it is taken away.
    for _ in 0..<40 {
        ride.tick()
        for _ in 0..<20 { motion.advance(by: 0.05, ride: ride.state, camera: .appleTV) }
    }
    #expect(motion.arch == nil)
    #expect(motion.zonePair(40).next == false)
}

@Test func aPacerPedalsOutOfStepWithTheRider() {
    var motion = WorldMotion(speed: 36, camera: .appleTV)
    motion.advance(by: 0.05, speed: 36, cadence: 90, camera: .appleTV)
    let pacer = motion.pacer(.threshold, number: 1, beside: .seated)
    #expect(pacer.position.x == -1.3)
    #expect(abs(pacer.position.z + 11) <= 0.5)
    #expect(pacer.parts[.leftCrank] != motion.rider(.seated)[.leftCrank])
}
