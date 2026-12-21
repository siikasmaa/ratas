// What a renderer is handed to show a world: each thing as a mesh, the picture of its colours, and
// where each corner reads its own. The app's RealityKit view and the package's own small renderer
// both draw from these, so what is tested here is what is shown.
//
// What is not in them, and so not drawn yet: shadows, fog, the bend of the road, the rounded edges
// of the cubes, the shine of the sun off a surface, the pattern on the water and the sun's disc. See "The look" in docs/cycling-app.md.

import Foundation

/// One thing to draw.
public struct WorldPiece: Sendable {
    public let mesh: VoxelMesh
    public let swatches: VoxelSwatches
    /// Where each corner of the mesh reads its colour in the picture.
    public let places: [SIMD2<Float>]
    /// 1 hides what is behind it. Less lets it through.
    public let opacity: Float

    public init(_ mesh: VoxelMesh, _ swatches: VoxelSwatches, opacity: Float = 1) {
        self.mesh = mesh
        self.swatches = swatches
        places = swatches.places(of: mesh)
        self.opacity = opacity
    }

    /// The colour a corner is shown in, in sRGB from 0 to 1.
    public func color(_ corner: Int) -> SIMD3<Float> {
        swatches.color(at: places[corner])
    }
}

extension VoxelMesh {
    /// The mesh turned and moved by a placement.
    public func placed(_ placement: RiderPlacement) -> VoxelMesh {
        var mesh = self
        mesh.positions = positions.map(placement.point)
        mesh.normals = normals.map(placement.turned)
        return mesh
    }
}

// MARK: - The land, the mountains, the clouds and the water

extension World {
    /// The picture of the land's colours. Every strip of every chunk reads from the same one.
    public var landSwatches: VoxelSwatches {
        VoxelSwatches(palette: look.palette.map(\.linear), jitter: WorldLook.landJitter, light: look.light)
    }

    /// The three strips of a chunk. This is the slow part of making a world, and can be done away from the screen.
    public func land(chunk: Int, swatches: VoxelSwatches) -> [WorldPiece] {
        meshes(chunk: chunk).map { WorldPiece($0, swatches) }
    }

    public func mountainPiece() -> WorldPiece {
        WorldPiece(
            mountains(),
            VoxelSwatches(palette: look.mountainPalette, jitter: WorldLook.mountainJitter, light: look.light))
    }

    /// The clouds, which glow a little with the colour of the horizon.
    public func cloudPiece() -> WorldPiece {
        WorldPiece(
            World.clouds(),
            VoxelSwatches(
                palette: [.zero, WorldLook.cloud.linear], jitter: WorldLook.cloudJitter, light: look.light,
                glow: look.sky[2].linear * WorldLook.cloudGlow))
    }

    /// The water as one flat sheet of one colour.
    public func waterPiece() -> WorldPiece {
        let sheet = water
        let size = SIMD3<Float>(sheet.max.x - sheet.min.x, 0.1, sheet.max.z - sheet.min.z)
        let centre = SIMD3<Float>((sheet.min.x + sheet.max.x) / 2, sheet.level - 0.05, (sheet.min.z + sheet.max.z) / 2)
        return WorldPiece(
            voxelBox(size: size, centre: centre, color: sheet.color.linear),
            VoxelSwatches(palette: [.zero, sheet.color.linear], jitter: 0, light: look.light))
    }
}

// MARK: - The arch and the kerb

extension WorldArch {
    /// The arch in the colour of the zone it leads to.
    public static func piece(zone: VoxelColor, light: WorldLight) -> WorldPiece {
        WorldPiece(mesh(), VoxelSwatches(palette: palette, jitter: WorldLook.archJitter, light: light, zone: zone.linear))
    }
}

extension WorldKerbs {
    /// How many pairs of blocks are in the zone's colour: every other pair along the road.
    public static let zonePairs = count / 4

    /// Every cream block of the kerb as one mesh, where the blocks are before the kerb is moved along.
    public static func creamPiece(light: WorldLight) -> WorldPiece {
        var mesh = VoxelMesh()
        for index in 0..<count {
            let block = kerb(index)
            if !block.zone { mesh.append(voxelBox(size: size, centre: block.centre, color: WorldLook.cream.linear)) }
        }
        return WorldPiece(mesh, VoxelSwatches(palette: [.zero, WorldLook.cream.linear], jitter: 0, light: light))
    }

    /// The two blocks of a pair in a zone's colour, one each side of the road, at z = 0. Every such
    /// pair is this mesh moved to `zonePairZ`.
    public static func zonePiece(zone: VoxelColor, light: WorldLight) -> WorldPiece {
        var mesh = VoxelMesh()
        for index in 0..<2 {
            var centre = kerb(index).centre
            centre.z = 0
            mesh.append(voxelBox(size: size, centre: centre, color: WorldLook.zoneMarker))
        }
        return WorldPiece(
            mesh, VoxelSwatches(palette: [.zero, WorldLook.zoneMarker], jitter: 0, light: light, zone: zone.linear))
    }

    /// Where along z a pair in the zone's colour is before the kerb is moved along. Pair 0 is the one furthest behind.
    public static func zonePairZ(_ pair: Int) -> Float {
        kerb(pair * 4).centre.z
    }
}

// MARK: - The rider

extension RiderModel {
    /// What to draw of each part, in the part's own frame: its cubes, or its boxes and then its disc.
    public func pieces(light: WorldLight) -> [RiderPartName: [WorldPiece]] {
        var pieces: [RiderPartName: [WorldPiece]] = [:]
        let cubes = VoxelSwatches(palette: kit.palette.map(\.linear), jitter: RiderModel.jitter, light: light)
        for part in parts {
            pieces[part.name] = [WorldPiece(part.mesh, cubes)]
        }
        for part in plainParts {
            var drawn: [WorldPiece] = []
            // The boxes of one part are all of one colour.
            if let colour = part.boxes.first?.color.linear {
                var mesh = VoxelMesh()
                for box in part.boxes {
                    mesh.append(voxelBox(size: box.size, centre: .zero, color: colour).placed(box.placement))
                }
                drawn.append(WorldPiece(mesh, VoxelSwatches(palette: [.zero, colour], jitter: 0, light: light)))
            }
            for disc in part.discs {
                // A disc takes no light and is seen from both sides.
                drawn.append(WorldPiece(
                    RiderModel.mesh(disc),
                    VoxelSwatches(palette: [.zero, disc.color.linear], jitter: 0, light: light, takesLight: false),
                    opacity: disc.opacity))
            }
            pieces[part.name] = drawn
        }
        return pieces
    }

    private static func mesh(_ disc: RiderDisc) -> VoxelMesh {
        var mesh = VoxelMesh()
        let colour = disc.color.linear
        for facing: Float in [1, -1] {
            let first = UInt32(mesh.positions.count)
            let corners = [SIMD3<Float>.zero] + (0..<disc.segments).map { step in
                let turn = Float(step) / Float(disc.segments) * 2 * Float.pi
                return SIMD3(cos(turn) * disc.radius, sin(turn) * disc.radius, 0)
            }
            for corner in corners {
                mesh.positions.append(corner)
                mesh.normals.append(SIMD3(0, 0, facing))
                mesh.colors.append(colour)
                mesh.slots.append(1)
                mesh.occlusion.append(3)
                mesh.shades.append(1)
            }
            for step in 0..<UInt32(disc.segments) {
                let (a, b) = (first + 1 + step, first + 1 + (step + 1) % UInt32(disc.segments))
                mesh.indices += facing > 0 ? [first, a, b] : [first, b, a]
            }
        }
        return mesh.placed(disc.placement)
    }
}
