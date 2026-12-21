// Draws one picture of a world to a file, from the same pieces and the same motion the app draws from.
//
//   voxel-still [--theme lake|dusk|alpine] [--view tv|sprint|climb|close|low|high]
//               [--pose seated|climbing|sprinting] [--start metres] [--speed km/h] [--zone 1|2|4|5|6] [--arch metres] [--next 1|2|4|5|6] [--pacer]
//               [--no-shadows] [--no-blur] [--fog] [--curve number] [--hill number] [--width pixels] [--out file.ppm]
//
// Without --fog, --curve and --hill the picture is what the app has to draw from. With them it shows
// what fog and the bend of the road would add, which the app does not draw yet. --no-shadows and
// --no-blur leave out what their names say.

import Foundation
import RatasKit

var options: [String: String] = [:]
var flags: Set<String> = []
var arguments = Array(CommandLine.arguments.dropFirst())
while !arguments.isEmpty {
    let name = arguments.removeFirst()
    guard name.hasPrefix("--") else { continue }
    if let value = arguments.first, !value.hasPrefix("--") {
        options[String(name.dropFirst(2))] = value
        arguments.removeFirst()
    } else {
        flags.insert(String(name.dropFirst(2)))
    }
}

func zone(_ name: String?) -> PowerZone? {
    switch name {
    case "1": .one
    case "2": .two
    case "4": .four
    case "5": .five
    case "6": .allOut
    default: nil
    }
}

let theme = WorldTheme(rawValue: options["theme"] ?? "lake") ?? .lake
let pose = RiderPose(rawValue: options["pose"] ?? "seated") ?? .seated
let camera: RideCamera = switch options["view"] {
case "sprint": .sprint
case "climb": .climb
case "close": .close
case "low": .low
case "high": .high
default: .appleTV
}
let speed = Double(options["speed"] ?? "") ?? 36
let width = Int(options["width"] ?? "") ?? 1280
let height = width * 9 / 16
let curve = Float(options["curve"] ?? "") ?? 0
let hill = Float(options["hill"] ?? "") ?? 0
let now = zone(options["zone"]) ?? .four
let next = zone(options["next"]) ?? .one
let archAhead = Double(options["arch"] ?? "")
let start = Double(options["start"] ?? "") ?? World.rideStart
let shadows = !flags.contains("no-shadows")
let blurs = !flags.contains("no-blur")

let world = World(theme: theme)
let look = world.look
let light = look.light
let fog = flags.contains("fog") ? Fog(color: light.shown(look.fog.linear), density: look.fogDensity) : nil

var motion = WorldMotion(speed: speed, camera: camera, start: start)
// A moment of riding, so that the legs and the wheels are somewhere.
for _ in 0..<20 { motion.advance(by: 0.05, speed: speed, cadence: 90, camera: camera) }
let archZ = archAhead.map { Float(-$0) }

let smooth = 2
var picture = Picture(width: width * smooth, height: height * smooth)
let lens = Lens(position: motion.eye, target: motion.target, fieldOfView: motion.view.fieldOfView)

@MainActor func draw(
    _ piece: WorldPiece, at placement: RiderPlacement = RiderPlacement(), bends: Bool = true, fogged: Bool = true,
    shadow: Float? = nil
) {
    let corners = piece.mesh.positions.indices.map { index -> Corner in
        var point = placement.point(piece.mesh.positions[index])
        if bends { point = worldBend(point, curve: curve, hill: hill) }
        return Corner(seen: lens.seen(point), place: piece.places[index])
    }
    let indices = piece.mesh.indices
    let paint: Paint = shadow.map { .shadow($0) } ?? .picture(piece.picture, opacity: piece.opacity)
    for triangle in stride(from: 0, to: indices.count, by: 3) {
        picture.draw(
            corners[Int(indices[triangle])], corners[Int(indices[triangle + 1])], corners[Int(indices[triangle + 2])],
            lens: lens, paint: paint, fog: fogged ? fog : nil)
    }
}

func moved(_ offset: SIMD3<Float>) -> RiderPlacement {
    RiderPlacement(position: offset)
}

// The sky goes where the camera goes and is behind everything.
let sky = WorldSky(look: look)
let skyPicture = WorldPicture(width: sky.width, height: sky.height, pixels: sky.pixels)
let skyCorners = sky.positions.indices.map { index in
    Corner(seen: lens.seen(lens.position + sky.positions[index] * WorldSky.radius), place: sky.places[index])
}
for triangle in stride(from: 0, to: sky.indices.count, by: 3) {
    picture.draw(
        skyCorners[Int(sky.indices[triangle])], skyCorners[Int(sky.indices[triangle + 1])],
        skyCorners[Int(sky.indices[triangle + 2])], lens: lens, paint: .picture(skyPicture, opacity: 1), far: true)
}

draw(world.mountainPiece(), bends: false, fogged: false)
draw(world.cloudPiece(), at: moved(SIMD3(motion.cloudDrift, 0, 0)), bends: false, fogged: false)
draw(world.waterPiece())

// The land and the kerb beside it, with their shadows or without.
let swatches = world.landSwatches
let land = shadows ? WorldLand(world) : nil
let cream = WorldKerbs.creamSwatches(light: light)
let kerbNow = WorldKerbs.zoneSwatches(zone: now.worldColor, light: light)
let kerbNext = WorldKerbs.zoneSwatches(zone: next.worldColor, light: light)
let plain = WorldLand.plainKerbs()
for chunk in 0..<World.chunkCount {
    let z = motion.chunkZ(chunk)
    for piece in land?.pieces(chunk: chunk, swatches: swatches) ?? world.land(chunk: chunk, swatches: swatches) {
        draw(piece, at: moved(SIMD3(0, 0, z)))
    }
    let kerbs = land?.kerbs(chunk: chunk) ?? plain
    draw(WorldPiece(kerbs.cream, cream), at: moved(SIMD3(0, 0, z)))
    for (pair, mesh) in kerbs.zone.enumerated() {
        let blocks = z + WorldKerbs.pairZ(pair * 2)
        draw(WorldPiece(mesh, WorldKerbs.showsNextZone(z: blocks, arch: archZ) ? kerbNext : kerbNow), at: moved(SIMD3(0, 0, z)))
    }
}
let dark = world.shadowOpacity
if let archZ, WorldArch.isSeen(z: archZ) {
    draw(WorldArch.piece(zone: next.worldColor, light: light), at: moved(SIMD3(0, 0, archZ)))
    if let land {
        let fallen = land.archShadow(at: motion.distance - Double(archZ))
        draw(WorldPiece(fallen, cream), at: moved(SIMD3(0, 0.005, archZ)), shadow: dark)
    }
}

/// The riders: each with the parts' placements, where it is on the road, and how much of the sun reaches it.
struct Riding {
    var model: RiderModel
    var parts: [RiderPartName: RiderPlacement]
    var position: SIMD3<Float>
    var bends: Bool
    var sun: (rider: Float, shadow: Float) = (1, 1)
}

var riders: [Riding] = []
if flags.contains("pacer") {
    let pacer = motion.pacer(.threshold, number: 1, beside: pose)
    riders.append(Riding(
        model: RiderModel(kit: RiderPacer.threshold.kit, pose: RiderPacer.pose(beside: pose)), parts: pacer.parts,
        position: pacer.position, bends: true))
}
riders.append(Riding(model: RiderModel(kit: .rider, pose: pose), parts: motion.rider(pose), position: RiderModel.roadPosition, bends: false))

// Each rider's shadow is the rider laid flat on the road, darker the more sun there is to lose.
if let land {
    let road = land.roadSun()
    let flat = ShadowFlattening(sun: light.sunDirection)
    for index in riders.indices {
        let rider = riders[index]
        riders[index].sun = motion.sun(at: rider.position, from: road, towards: light.sunDirection)
        let pieces = rider.model.pieces(light: light)
        for name in RiderPartName.allCases {
            guard let placement = rider.parts[name] else { continue }
            for piece in pieces[name] ?? [] where piece.opacity >= 1 {
                var fallen = piece.mesh.placed(placement)
                fallen.positions = fallen.positions.map { flat.point($0) + rider.position + SIMD3(0, 0.01, 0) }
                draw(WorldPiece(fallen, cream), bends: rider.bends, shadow: dark * riders[index].sun.shadow)
            }
        }
    }
}

// The world is smeared by speed. The riders are drawn over it afterwards and stay sharp.
var shown = picture.smaller(by: smooth)
if blurs {
    shown = shown.blurred(
        lens: lens, travel: WorldBlur.travel(speed: motion.speed, right: lens.right, up: lens.up, back: lens.back))
}
picture = Picture(width: width * smooth, height: height * smooth)
for rider in riders {
    let pieces = rider.model.pieces(light: light, sunlight: Float(RiderModel.sunStep(rider.sun.rider)) / Float(RiderModel.sunSteps))
    // What lets the road through is drawn last.
    for solid in [true, false] {
        for name in RiderPartName.allCases {
            guard let placement = rider.parts[name] else { continue }
            for piece in pieces[name] ?? [] where (piece.opacity >= 1) == solid {
                draw(piece, at: moved(rider.position).placing(placement), bends: rider.bends)
            }
        }
    }
}
shown.lay(picture.smaller(by: smooth))

let out = options["out"] ?? "still.ppm"
try shown.ppm().write(to: URL(fileURLWithPath: out))
print("\(out): \(width) x \(height), \(theme.rawValue), \(camera.name)")
