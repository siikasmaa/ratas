// Cubes on a grid, and the mesh that draws them. The world, the arch and the
// rider are all grids like this. See "The look" in docs/cycling-app.md.
//
// The mesh is the one the canvas builds: a square for every face of a cube
// that has no cube against it, a darker corner where cubes meet, and a
// shade of its own for every cube. There are no textures.

import Foundation

/// A colour as it is written in the design: sRGB, eight bits a channel.
public struct VoxelColor: Hashable, Sendable {
    public var hex: UInt32

    public init(_ hex: UInt32) {
        self.hex = hex
    }

    /// The channels from 0 to 1, as written.
    public var srgb: SIMD3<Float> {
        SIMD3(Float((hex >> 16) & 0xFF), Float((hex >> 8) & 0xFF), Float(hex & 0xFF)) / 255
    }

    /// The channels from 0 to 1 in linear light, which is what shading multiplies.
    public var linear: SIMD3<Float> {
        let c = srgb
        func curve(_ v: Float) -> Float {
            v < 0.04045 ? v * 0.0773993808 : pow((v + 0.055) / 1.055, 2.4)
        }
        return SIMD3(curve(c.x), curve(c.y), curve(c.z))
    }
}

/// A box of cells. A cell is 0 when empty and otherwise a place in a palette.
public struct VoxelGrid: Sendable {
    public let nx: Int
    public let ny: Int
    public let nz: Int
    public var cells: [UInt8]

    public init(nx: Int, ny: Int, nz: Int) {
        self.nx = nx
        self.ny = ny
        self.nz = nz
        cells = [UInt8](repeating: 0, count: nx * ny * nz)
    }

    public subscript(x: Int, y: Int, z: Int) -> UInt8 {
        get { cells[x + y * nx + z * nx * ny] }
        set { cells[x + y * nx + z * nx * ny] = newValue }
    }

    /// The cell, or empty outside the box.
    public func at(_ x: Int, _ y: Int, _ z: Int) -> UInt8 {
        x < 0 || y < 0 || z < 0 || x >= nx || y >= ny || z >= nz ? 0 : cells[x + y * nx + z * nx * ny]
    }
}

/// Triangles for a grid, four corners to a face and none shared.
public struct VoxelMesh: Sendable {
    public var positions: [SIMD3<Float>] = []
    public var normals: [SIMD3<Float>] = []
    /// The palette's colour in linear light, times the corner's darkening and the cube's shade.
    public var colors: [SIMD3<Float>] = []
    /// The cell's place in the palette, for a renderer that colours by its own means.
    public var slots: [UInt8] = []
    /// How open the corner is, from 0, in a corner between two cubes, to 3, in the open.
    public var occlusion: [UInt8] = []
    /// The cube's own shade, near 1.
    public var shades: [Float] = []
    /// How much of the sun's light the corner has lost to what stands in its way, from 0 in the
    /// sun to 1 in shadow. It is 0 until a `WorldLand` has worked it out.
    public var shadows: [Float] = []
    public var indices: [UInt32] = []

    public init() {}

    public var faces: Int { indices.count / 6 }

    /// Adds another mesh's faces to this one.
    public mutating func append(_ other: VoxelMesh) {
        let first = UInt32(positions.count)
        positions += other.positions
        normals += other.normals
        colors += other.colors
        slots += other.slots
        occlusion += other.occlusion
        shades += other.shades
        shadows += other.shadows
        indices += other.indices.map { $0 + first }
    }

    /// The mesh somewhere else.
    public func moved(by offset: SIMD3<Float>) -> VoxelMesh {
        var mesh = self
        mesh.positions = positions.map { $0 + offset }
        return mesh
    }
}

/// How much of the light a corner keeps, by how open it is.
public let voxelOcclusion: [Float] = [0.5, 0.68, 0.85, 1]

/// The same number for the same three whole numbers, from 0 up to 1. Everything
/// random in the world comes from this, so a world is the same every time.
public func voxelHash(_ a: Int32, _ b: Int32 = 0, _ c: Int32 = 0) -> Double {
    var n = UInt32(bitPattern: a &* 374_761_393 &+ b &* 668_265_263 &+ c &* 607_000_170)
    n = (n ^ (n >> 13)) &* 1_274_126_177
    return Double(n ^ (n >> 16)) / 4_294_967_296
}

private struct Face {
    var n: SIMD3<Int>
    var u: SIMD3<Int>
    var v: SIMD3<Int>
}

private let faces: [Face] = [
    Face(n: SIMD3(1, 0, 0), u: SIMD3(0, 1, 0), v: SIMD3(0, 0, 1)),
    Face(n: SIMD3(-1, 0, 0), u: SIMD3(0, 0, 1), v: SIMD3(0, 1, 0)),
    Face(n: SIMD3(0, 1, 0), u: SIMD3(0, 0, 1), v: SIMD3(1, 0, 0)),
    Face(n: SIMD3(0, -1, 0), u: SIMD3(1, 0, 0), v: SIMD3(0, 0, 1)),
    Face(n: SIMD3(0, 0, 1), u: SIMD3(1, 0, 0), v: SIMD3(0, 1, 0)),
    Face(n: SIMD3(0, 0, -1), u: SIMD3(0, 1, 0), v: SIMD3(1, 0, 0)),
]

/// The mesh of a grid.
///
/// The outermost cells in x and z are not drawn. They are there so that a
/// neighbouring grid's cubes can be known, and a face between the two left out.
///
/// - Parameters:
///   - size: The edge of a cube.
///   - origin: Where the corner of cell 0, 0, 0 is.
///   - palette: The colour of each cell value. Place 0 is never read.
///   - jitter: How far a cube's shade may be from 1, either way.
///   - bottom: Whether faces that look down are drawn. Land needs none.
public func voxelMesh(
    _ grid: VoxelGrid, size: Float, origin: SIMD3<Float>, palette: [VoxelColor],
    jitter: Float = 0.07, bottom: Bool = false, seed: Int = 1
) -> VoxelMesh {
    voxelMesh(grid, size: size, origin: origin, linear: palette.map(\.linear), jitter: jitter, bottom: bottom, seed: seed)
}

/// The mesh of a grid whose palette is given in linear light, for colours that
/// are mixed and so have no place among the written ones.
public func voxelMesh(
    _ grid: VoxelGrid, size: Float, origin: SIMD3<Float>, linear: [SIMD3<Float>],
    jitter: Float = 0.07, bottom: Bool = false, seed: Int = 1
) -> VoxelMesh {
    var mesh = VoxelMesh()
    guard grid.nx > 2, grid.nz > 2 else { return mesh }
    let sides = faces
    for z in 1..<(grid.nz - 1) {
        for y in 0..<grid.ny {
            for x in 1..<(grid.nx - 1) {
                let cell = grid[x, y, z]
                guard cell != 0 else { continue }
                let at = SIMD3(x, y, z)
                let colour = linear[Int(cell)]
                let shade = 1 + Float(voxelHash(Int32(truncatingIfNeeded: x + seed * 91), Int32(y), Int32(z)) - 0.5) * 2 * jitter
                for side in 0..<6 {
                    if side == 3 && !bottom { continue }
                    let face = sides[side]
                    let out = at &+ face.n
                    if grid.at(out.x, out.y, out.z) != 0 { continue }
                    let first = UInt32(mesh.positions.count)
                    let normal = SIMD3<Float>(Float(face.n.x), Float(face.n.y), Float(face.n.z))
                    let corner = at &+ SIMD3(max(face.n.x, 0), max(face.n.y, 0), max(face.n.z, 0))
                    // How open the first and third corners are, less the second and fourth.
                    var lean = 0
                    for turn in 0..<4 {
                        let p = turn == 1 || turn == 2 ? 1 : 0
                        let q = turn >= 2 ? 1 : 0
                        let du = face.u &* (p * 2 - 1)
                        let dv = face.v &* (q * 2 - 1)
                        let a = grid.at(out.x + du.x, out.y + du.y, out.z + du.z) != 0 ? 1 : 0
                        let b = grid.at(out.x + dv.x, out.y + dv.y, out.z + dv.z) != 0 ? 1 : 0
                        let c = grid.at(out.x + du.x + dv.x, out.y + du.y + dv.y, out.z + du.z + dv.z) != 0 ? 1 : 0
                        let level = a == 1 && b == 1 ? 0 : 3 - a - b - c
                        lean += turn % 2 == 0 ? level : -level
                        let cube = corner &+ face.u &* p &+ face.v &* q
                        mesh.positions.append(SIMD3<Float>(Float(cube.x), Float(cube.y), Float(cube.z)) * size + origin)
                        mesh.normals.append(normal)
                        let lit = colour * (voxelOcclusion[level] * shade)
                        mesh.colors.append(SIMD3(min(1, lit.x), min(1, lit.y), min(1, lit.z)))
                        mesh.slots.append(cell)
                        mesh.occlusion.append(UInt8(level))
                        mesh.shades.append(shade)
                        mesh.shadows.append(0)
                    }
                    // The diagonal goes the way that keeps the darkening even across the square.
                    let order: SIMD4<UInt32> = lean > 0 ? SIMD4(0, 1, 2, 3) : SIMD4(1, 2, 3, 0)
                    mesh.indices.append(first + order[0])
                    mesh.indices.append(first + order[1])
                    mesh.indices.append(first + order[2])
                    mesh.indices.append(first + order[0])
                    mesh.indices.append(first + order[2])
                    mesh.indices.append(first + order[3])
                }
            }
        }
    }
    return mesh
}

/// A plain box as a mesh of six faces, for what the canvas draws as a block and not as cubes.
/// Every corner is in the open and the shade is 1.
///
/// - Parameters:
///   - slot: The box's place in a palette.
///   - color: Its colour in linear light.
public func voxelBox(size: SIMD3<Float>, centre: SIMD3<Float>, slot: UInt8 = 1, color: SIMD3<Float>) -> VoxelMesh {
    var mesh = VoxelMesh()
    let half = size / 2
    for face in faces {
        let first = UInt32(mesh.positions.count)
        let n = SIMD3<Float>(Float(face.n.x), Float(face.n.y), Float(face.n.z))
        let u = SIMD3<Float>(Float(face.u.x), Float(face.u.y), Float(face.u.z))
        let v = SIMD3<Float>(Float(face.v.x), Float(face.v.y), Float(face.v.z))
        for turn in 0..<4 {
            let p: Float = turn == 1 || turn == 2 ? 1 : -1
            let q: Float = turn >= 2 ? 1 : -1
            mesh.positions.append(centre + (n + u * p + v * q) * half)
            mesh.normals.append(n)
            mesh.colors.append(color)
            mesh.slots.append(slot)
            mesh.occlusion.append(3)
            mesh.shades.append(1)
            mesh.shadows.append(0)
        }
        mesh.indices += [first, first + 1, first + 2, first, first + 2, first + 3]
    }
    return mesh
}
