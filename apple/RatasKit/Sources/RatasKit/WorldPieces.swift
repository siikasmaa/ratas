// What a renderer is handed to show a world: each thing as a mesh, the picture of its colours, and
// where each corner reads its own. The app's RealityKit view and the package's own small renderer
// both draw from these, so what is tested here is what is shown.
//
// The land's shadows are in them: see WorldShade.swift. What is not, and so not drawn yet: fog, the
// bend of the road, the rounded edges of the cubes, the shine of the sun off a surface, the pattern
// on the water, shadows on the water and the sun's disc. See "The look" in docs/cycling-app.md.

import Foundation

/// One thing to draw.
public struct WorldPiece: Sendable {
    public let mesh: VoxelMesh
    /// The picture its colours are read from.
    public let picture: WorldPicture
    /// Where each corner of the mesh reads its colour in the picture.
    public let places: [SIMD2<Float>]
    /// 1 hides what is behind it. Less lets it through.
    public let opacity: Float

    public init(_ mesh: VoxelMesh, _ swatches: VoxelSwatches, opacity: Float = 1) {
        self.mesh = mesh
        picture = swatches.picture
        places = swatches.places(of: mesh)
        self.opacity = opacity
    }

    /// A piece whose picture was painted for it, corner by corner.
    public init(_ mesh: VoxelMesh, picture: WorldPicture, places: [SIMD2<Float>], opacity: Float = 1) {
        self.mesh = mesh
        self.picture = picture
        self.places = places
        self.opacity = opacity
    }

    /// The colour a corner is shown in, in sRGB from 0 to 1.
    public func color(_ corner: Int) -> SIMD3<Float> {
        picture.color(at: places[corner])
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
        VoxelSwatches(palette: look.palette.map(\.linear), jitter: WorldLook.landJitter, light: look.light, shadows: true)
    }

    /// The three strips of a chunk with no shadows on them. `WorldLand.pieces` gives them with theirs.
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

// MARK: - The arch

extension WorldArch {
    /// The arch in the colour of the zone it leads to.
    public static func piece(zone: VoxelColor, light: WorldLight) -> WorldPiece {
        WorldPiece(mesh(), VoxelSwatches(palette: palette, jitter: WorldLook.archJitter, light: light, zone: zone.linear))
    }
}

// MARK: - The rider

extension RiderModel {
    /// How many steps there are from a rider in shadow to a rider in the sun. A renderer keeps
    /// the rider's colours ready for each and shows the nearest.
    public static let sunSteps = 8

    /// The step nearest an amount of sun from 0 to 1.
    public static func sunStep(_ sunlight: Float) -> Int {
        Int((min(1, max(0, sunlight)) * Float(sunSteps)).rounded())
    }

    /// The pictures a rider's colours are read from, in a given amount of sun: one for all the
    /// parts made of cubes, and for each plain part one for its boxes and one for each disc.
    private func swatches(light: WorldLight, sunlight: Float) -> (cubes: VoxelSwatches, plain: [[VoxelSwatches]]) {
        let cubes = VoxelSwatches(
            palette: kit.palette.map(\.linear), jitter: RiderModel.jitter, light: light, sunlight: sunlight)
        let plain = plainParts.map { part in
            var all: [VoxelSwatches] = []
            // The boxes of one part are all of one colour.
            if let colour = part.boxes.first?.color.linear {
                all.append(VoxelSwatches(palette: [.zero, colour], jitter: 0, light: light, sunlight: sunlight))
            }
            for disc in part.discs {
                // A disc takes no light.
                all.append(VoxelSwatches(palette: [.zero, disc.color.linear], jitter: 0, light: light, takesLight: false))
            }
            return all
        }
        return (cubes, plain)
    }

    /// What to draw of each part, in the part's own frame: its cubes, or its boxes and then its disc.
    ///
    /// - Parameter sunlight: How much of the sun reaches the rider, from 0 under a tree to 1.
    public func pieces(light: WorldLight, sunlight: Float = 1) -> [RiderPartName: [WorldPiece]] {
        var pieces: [RiderPartName: [WorldPiece]] = [:]
        let swatches = swatches(light: light, sunlight: sunlight)
        for part in parts {
            pieces[part.name] = [WorldPiece(part.mesh, swatches.cubes)]
        }
        for (part, colours) in zip(plainParts, swatches.plain) {
            var drawn: [WorldPiece] = []
            var colours = colours[...]
            if let colour = part.boxes.first?.color.linear, let boxes = colours.popFirst() {
                var mesh = VoxelMesh()
                for box in part.boxes {
                    mesh.append(voxelBox(size: box.size, centre: .zero, color: colour).placed(box.placement))
                }
                drawn.append(WorldPiece(mesh, boxes))
            }
            for (disc, picture) in zip(part.discs, colours) {
                // A disc is seen from both sides.
                drawn.append(WorldPiece(RiderModel.mesh(disc), picture, opacity: disc.opacity))
            }
            pieces[part.name] = drawn
        }
        return pieces
    }

    /// Only the pictures of `pieces(light:sunlight:)`, piece for piece. The sun changes a rider's
    /// colours and nothing else, so a renderer makes the pieces once and takes these for every
    /// other amount of sun. Pieces that read the same colours get pictures that are equal.
    public func pictures(light: WorldLight, sunlight: Float) -> [RiderPartName: [WorldPicture]] {
        var pictures: [RiderPartName: [WorldPicture]] = [:]
        let swatches = swatches(light: light, sunlight: sunlight)
        for part in parts {
            pictures[part.name] = [swatches.cubes.picture]
        }
        for (part, colours) in zip(plainParts, swatches.plain) {
            pictures[part.name] = colours.map(\.picture)
        }
        return pictures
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
                mesh.shadows.append(0)
            }
            for step in 0..<UInt32(disc.segments) {
                let (a, b) = (first + 1 + step, first + 1 + (step + 1) % UInt32(disc.segments))
                mesh.indices += facing > 0 ? [first, a, b] : [first, b, a]
            }
        }
        return mesh.placed(disc.placement)
    }
}
