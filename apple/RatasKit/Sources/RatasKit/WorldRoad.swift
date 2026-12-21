// What is on the road and is not land: the arch the rider passes under when
// the zone changes, the kerb blocks that carry the zone's colour, and the bend
// that turns a straight world into a curve and a hill. See "The look" in
// docs/cycling-app.md.
//
// The numbers are the canvas engine's own.

import Foundation

// MARK: - The bend

/// Where a point of the world is drawn. The world is built straight, and is
/// moved sideways and up by how far ahead of the rider it is. What is behind
/// the rider stays where it is. The land, the water, the kerbs and the arch
/// are bent. The mountains, the clouds and the sky are not.
///
/// - Parameters:
///   - curve: Metres sideways for a metre ahead, squared. Positive bends to the right.
///   - hill: The slope the road ahead comes to, well beyond 30 m.
public func worldBend(_ point: SIMD3<Float>, curve: Float, hill: Float) -> SIMD3<Float> {
    let ahead = max(0, -point.z)
    return SIMD3(point.x + curve * ahead * ahead, point.y + hill * ahead * ahead / (ahead + 30), point.z)
}

/// The curve when the road is left to wind by itself: it swings to both sides
/// of `curve` as the rider goes, a turn and back in about a kilometre.
public func worldWindingCurve(_ curve: Float, distance: Double) -> Float {
    Float(Double(curve) * sin(distance * 0.0065 + 1.2) * 1.4)
}

// MARK: - The zone's colour

/// The colour a cube of the kerb or the arch is drawn in. A cube whose red is
/// low is a marker, and takes the zone's colour in place of its own. Others
/// keep theirs.
///
/// - Parameters:
///   - colour: The cube's own colour at this corner, in linear light, as the mesh has it.
///   - zone: The zone's colour in linear light.
public func worldZoneColor(_ colour: SIMD3<Float>, zone: SIMD3<Float>) -> SIMD3<Float> {
    colour.x < 0.35 ? zone * (0.7 + colour.y) : colour
}

/// A cube in the zone's colour also glows with this much of it.
public let worldZoneGlow: Float = 0.45

// MARK: - The arch

/// The arch over the road where the zone changes: two pillars and a bar,
/// 11 m wide, 7 m high and 1 m deep, with 9 m clear between the pillars.
public enum WorldArch: Sendable {
    /// What its cubes are. The marker and the foot are drawn in the colour of the zone to come.
    public static let marker: UInt8 = 1
    /// A cream stripe along the underside of the bar.
    public static let stripe: UInt8 = 2
    /// The lowest cube of each pillar, darker than the rest.
    public static let foot: UInt8 = 3

    public static let cubeSize: Float = 0.5
    /// Where the corner of cell 0, 0, 0 is, with the arch standing at z = 0.
    public static let origin = SIMD3<Float>(-6, 0, -1)

    /// Its palette in linear light. Place 0 is never read.
    public static let palette: [SIMD3<Float>] = [
        SIMD3(0, 0, 0), WorldLook.zoneMarker, WorldLook.cream.linear, WorldLook.archFoot.linear,
    ]

    /// Whether a cube is drawn in the zone's colour, by its place in the palette.
    public static func takesZoneColor(_ slot: UInt8) -> Bool {
        slot == marker || slot == foot
    }

    /// The arch as cubes of half a metre, two deep. The cells are `marker`, `stripe` and `foot`.
    public static func grid() -> VoxelGrid {
        var grid = VoxelGrid(nx: 24, ny: 16, nz: 4)
        for y in 0..<14 {
            for x in 1..<23 {
                for z in 1..<3 {
                    let pillar = abs(Double(x) - 11.5) > 8.6
                    if pillar || y > 10 {
                        grid[x, y, z] = y < 1 ? foot : y == 11 && !pillar ? stripe : marker
                    }
                }
            }
        }
        return grid
    }

    /// Its mesh, in metres, undersides drawn. `slots` says what each corner's cube is.
    public static func mesh() -> VoxelMesh {
        voxelMesh(grid(), size: cubeSize, origin: origin, linear: palette, jitter: WorldLook.archJitter, bottom: true)
    }

    /// Where the arch stands along z.
    ///
    /// - Parameters:
    ///   - at: How far the rider will have ridden when passing under it, in metres.
    ///   - distance: How far the rider has ridden.
    public static func z(at: Double, distance: Double) -> Float {
        Float(-(at - distance))
    }

    /// The arch is drawn from 330 m ahead until it is 12 m behind the rider.
    public static func isSeen(z: Float) -> Bool {
        z < 12 && z > -330
    }
}

// MARK: - The kerb

/// One block of the kerb.
public struct WorldKerb: Equatable, Sendable {
    /// The middle of the block, before the kerb is moved along.
    public var centre: SIMD3<Float>
    /// Whether it is drawn in the zone's colour. The others are cream.
    public var zone: Bool
}

/// The blocks along both edges of the road, every other one in the colour of
/// the zone. They are boxes, not cubes of a grid.
public enum WorldKerbs: Sendable {
    /// 192 on each side.
    public static let count = 384
    /// Across, up and along, in metres.
    public static let size = SIMD3<Float>(0.5, 0.36, 1)
    /// From one block to the next on the same side.
    public static let spacing: Float = 2
    /// From one block in the zone's colour to the next.
    public static let period: Float = 4
    public static let roughness: Float = 0.5

    /// A block by its number, from 0. Even numbers are on the left and odd on
    /// the right, a pair at each 2 m from 20 m behind the rider to 362 m ahead.
    public static func kerb(_ index: Int) -> WorldKerb {
        let side: Float = index % 2 == 0 ? -1 : 1
        let pair = index >> 1
        return WorldKerb(centre: SIMD3(side * 3.75, 0.14, Float(-pair * 2 + 20)), zone: pair % 2 == 0)
    }

    /// How far along z the whole kerb is moved when the rider has ridden
    /// `distance` metres. It comes back to its place every `period`.
    public static func offset(distance: Double) -> Float {
        Float(distance.truncatingRemainder(dividingBy: Double(period)))
    }

    /// Whether a block at `z` already shows the colour of the zone to come:
    /// the blocks beyond the arch do, and the nearer ones show the zone the
    /// rider is in. With no arch, none do.
    public static func showsNextZone(z: Float, arch: Float?) -> Bool {
        z < (arch ?? -9999)
    }

    /// A block's colour in linear light.
    public static func color(_ kerb: WorldKerb, zone: SIMD3<Float>) -> SIMD3<Float> {
        worldZoneColor(kerb.zone ? WorldLook.zoneMarker : WorldLook.cream.linear, zone: zone)
    }
}
