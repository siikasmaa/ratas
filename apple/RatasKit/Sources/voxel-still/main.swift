// Draws one picture of a world to a file, from the same pieces and the same motion the app draws from.
//
//   voxel-still [--theme lake|dusk|alpine] [--view tv|sprint|climb|close|low|high]
//               [--pose seated|climbing|sprinting] [--start metres] [--speed km/h] [--zone 1|2|4|5|6] [--arch metres] [--next 1|2|4|5|6] [--pacer]
//               [--fog] [--curve number] [--hill number] [--width pixels] [--out file.ppm]
//
// Without --fog, --curve and --hill the picture is what the app has to draw from. With them it shows
// what fog and the bend of the road would add, which the app does not draw yet.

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

@MainActor func draw(_ piece: WorldPiece, at placement: RiderPlacement = RiderPlacement(), bends: Bool = true, fogged: Bool = true) {
    let corners = piece.mesh.positions.indices.map { index -> Corner in
        var point = placement.point(piece.mesh.positions[index])
        if bends { point = worldBend(point, curve: curve, hill: hill) }
        return Corner(seen: lens.seen(point), color: piece.color(index))
    }
    let indices = piece.mesh.indices
    for triangle in stride(from: 0, to: indices.count, by: 3) {
        picture.draw(
            corners[Int(indices[triangle])], corners[Int(indices[triangle + 1])], corners[Int(indices[triangle + 2])],
            lens: lens, fog: fogged ? fog : nil, opacity: piece.opacity)
    }
}

func moved(_ offset: SIMD3<Float>) -> RiderPlacement {
    RiderPlacement(position: offset)
}

// The sky goes where the camera goes and is behind everything.
let sky = WorldSky(look: look)
let skyCorners = sky.positions.indices.map { index in
    Corner(seen: lens.seen(lens.position + sky.positions[index] * WorldSky.radius), color: sky.color(at: sky.places[index]))
}
for triangle in stride(from: 0, to: sky.indices.count, by: 3) {
    picture.draw(
        skyCorners[Int(sky.indices[triangle])], skyCorners[Int(sky.indices[triangle + 1])],
        skyCorners[Int(sky.indices[triangle + 2])], lens: lens, far: true)
}

draw(world.mountainPiece(), bends: false, fogged: false)
draw(world.cloudPiece(), at: moved(SIMD3(motion.cloudDrift, 0, 0)), bends: false, fogged: false)
draw(world.waterPiece())

let land = world.landSwatches
for chunk in 0..<World.chunkCount {
    for piece in world.land(chunk: chunk, swatches: land) {
        draw(piece, at: moved(SIMD3(0, 0, motion.chunkZ(chunk))))
    }
}

draw(WorldKerbs.creamPiece(light: light), at: moved(SIMD3(0, 0, motion.kerbOffset)))
let kerbNow = WorldKerbs.zonePiece(zone: now.worldColor, light: light)
let kerbNext = WorldKerbs.zonePiece(zone: next.worldColor, light: light)
for pair in 0..<WorldKerbs.zonePairs {
    let z = WorldKerbs.zonePairZ(pair) + motion.kerbOffset
    draw(WorldKerbs.showsNextZone(z: z, arch: archZ) ? kerbNext : kerbNow, at: moved(SIMD3(0, 0, z)))
}
if let archZ, WorldArch.isSeen(z: archZ) {
    draw(WorldArch.piece(zone: next.worldColor, light: light), at: moved(SIMD3(0, 0, archZ)))
}

@MainActor func draw(_ model: RiderModel, parts: [RiderPartName: RiderPlacement], at position: SIMD3<Float>, bends: Bool) {
    let pieces = model.pieces(light: light)
    // What lets the road through is drawn last.
    for solid in [true, false] {
        for name in RiderPartName.allCases {
            guard let placement = parts[name] else { continue }
            for piece in pieces[name] ?? [] where (piece.opacity >= 1) == solid {
                draw(piece, at: moved(position).placing(placement), bends: bends)
            }
        }
    }
}

if flags.contains("pacer") {
    let pacer = motion.pacer(.threshold, number: 1, beside: pose)
    draw(RiderModel(kit: RiderPacer.threshold.kit, pose: RiderPacer.pose(beside: pose)), parts: pacer.parts, at: pacer.position, bends: true)
}
draw(RiderModel(kit: .rider, pose: pose), parts: motion.rider(pose), at: RiderModel.roadPosition, bends: false)

let out = options["out"] ?? "still.ppm"
try picture.ppm(smaller: smooth).write(to: URL(fileURLWithPath: out))
print("\(out): \(width) x \(height), \(theme.rawValue), \(camera.name)")
