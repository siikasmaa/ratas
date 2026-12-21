// The shadows of a world. See "How the world looks" in docs/cycling-app.md.
//
// The canvas draws its shadows afresh for every picture, from the sun's side. A renderer that
// cannot do that can still show them, because the sun does not move and the land does not change:
// what stands between a place and the sun is worked out once, here, and written into the colours
// the renderer reads. What moves, the riders and the arch, throws its shadow another way: as
// flat shapes laid on the road.
//
// Places are given as the meshes give them, in metres, with x to the right, y up and z = -along:
// the loop starts at z = 0 and runs towards -z, and comes round again every 384 m.

import Foundation

/// All the land of a world at once: every cube of the loop, and so what stands between any place and the sun.
///
/// Making one builds the cubes of the whole loop, which takes a moment. It can be done away from the screen.
public struct WorldLand: Sendable {
    public let world: World
    /// A grid for each strip of each chunk: three for chunk 0, then three for chunk 1.
    private let grids: [VoxelGrid]
    /// Whether there is a cube, for every cube of the middle strip along the whole loop, then of
    /// the left strip, then of the right.
    private let cubes: [UInt8]
    /// For each column half a metre square over the whole land, how high its highest cube
    /// reaches, in half metres.
    private let tops: [Int16]
    /// The highest any cube reaches, in half metres.
    private let highest: Int
    /// Towards the sun.
    private let sun: SIMD3<Double>

    /// The canvas's sun is this far from the middle of what it lights, and nothing further
    /// off than that throws a shadow.
    public static let sunDistance = 89.0
    /// How far from a face its light is looked for, in metres, so that the face is not in its own way.
    static let nudge: Float = 0.02

    /// Half-metre columns across the land, and along the loop.
    private static let across = 336
    private static let along = 768
    /// Where the left strip's cubes begin among `cubes`, and the right strip's.
    private static let leftStart = 64 * 76 * 768
    private static let rightStart = leftStart + 68 * 76 * 384

    public init(_ world: World) {
        self.world = world
        var grids: [VoxelGrid] = []
        for chunk in 0..<World.chunkCount {
            grids += world.grids(chunk: chunk)
        }
        self.grids = grids

        var cubes = [UInt8](repeating: 0, count: WorldLand.rightStart + 68 * 46 * 384)
        var tops = [Int16](repeating: Int16.min, count: WorldLand.across * WorldLand.along)
        var highest = Int(Int16.min)
        cubes.withUnsafeMutableBufferPointer { cubes in
            tops.withUnsafeMutableBufferPointer { tops in
                for chunk in 0..<World.chunkCount {
                    for strip in WorldStrip.allCases {
                        let grid = grids[chunk * 3 + strip.rawValue]
                        let centre = strip == .centre
                        // How high the bottom of the strip is, in half metres, and how many half metres a cube is.
                        let floor = strip == .right ? -48 : -32
                        let cube = centre ? 1 : 2
                        let (nx, ny) = (grid.nx, grid.ny)
                        let wide = nx - 2
                        let start = centre ? 0 : strip == .left ? WorldLand.leftStart : WorldLand.rightStart
                        grid.cells.withUnsafeBufferPointer { cells in
                            for z in 1..<(grid.nz - 1) {
                                // How far along the loop the row of cubes is, in cubes.
                                let row = centre ? chunk * 96 + 96 - z : chunk * 48 + 48 - z
                                for x in 1..<(nx - 1) {
                                    let column = x + z * nx * ny
                                    var top = -1
                                    for y in 0..<ny where cells[column + y * nx] != 0 {
                                        cubes[start + x - 1 + y * wide + row * wide * ny] = 1
                                        top = y
                                    }
                                    guard top >= 0 else { continue }
                                    let reaches = (top + 1) * cube + floor
                                    highest = max(highest, reaches)
                                    let first = centre ? x - 33 : strip == .left ? (x - 1) * 2 - 168 : (x - 1) * 2 + 32
                                    for a in (row * cube)..<(row * cube + cube) {
                                        for i in first..<(first + cube) {
                                            tops[i + 168 + a * WorldLand.across] = Int16(reaches)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        self.cubes = cubes
        self.tops = tops
        self.highest = highest

        let towards = world.look.light.sunDirection
        sun = SIMD3(Double(towards.x), Double(towards.y), Double(towards.z))
    }

    /// The cubes of one strip of one chunk.
    public func grid(chunk: Int, strip: WorldStrip) -> VoxelGrid {
        grids[WorldLand.wrapped(chunk) * 3 + strip.rawValue]
    }

    private static func wrapped(_ chunk: Int) -> Int {
        ((chunk % World.chunkCount) + World.chunkCount) % World.chunkCount
    }

    /// Where a chunk's meshes are in the land: a chunk's own start is at z = 0.
    public static func offset(chunk: Int) -> SIMD3<Float> {
        SIMD3(0, 0, -Float(wrapped(chunk)) * World.chunkLength)
    }

    // MARK: Whether the sun reaches a place

    /// The land as plain numbers, for asking about very many places quickly. It is written
    /// without vectors and without arrays so that it is quick in a build that is not optimised too.
    private struct Caster {
        let cubes: UnsafePointer<UInt8>
        let tops: UnsafePointer<Int16>
        let highest: Int
        let sunX: Double
        let sunY: Double
        let sunZ: Double
        /// The top of a kerb block, and half its width.
        let kerbTop = Double(WorldKerbs.size.y) / 2 + 0.14
        let kerbHalf = Double(WorldKerbs.size.x) / 2

        /// Whether a block of the kerb is between a place and the sun. The kerb is not made of the
        /// land's cubes: its blocks stand at every 2 m along both edges of the road.
        func kerbStands(_ x: Double, _ y: Double, _ z: Double) -> Bool {
            guard y < kerbTop, sunX != 0 else { return false }
            // The light is below the top of the kerb until here.
            let low = (kerbTop - y) / sunY
            var side = -1.0
            while side < 2 {
                let a = (side * 3.75 - kerbHalf - x) / sunX
                let b = (side * 3.75 + kerbHalf - x) / sunX
                let from = a < b ? (a > 0 ? a : 0) : (b > 0 ? b : 0)
                let last = a < b ? b : a
                let to = last < low ? last : low
                if from < to {
                    let z0 = z + from * sunZ
                    let z1 = z + to * sunZ
                    // A block is a metre long, and there is a metre between it and the next.
                    let first = ((z0 < z1 ? z0 : z1) + 0.5) / 2
                    let second = ((z0 < z1 ? z1 : z0) + 0.5) / 2
                    let firstWhole = first.rounded(.down)
                    if firstWhole != second.rounded(.down) || first - firstWhole < 0.5 { return true }
                }
                side += 2
            }
            return false
        }

        /// Whether the sun reaches a place: whether nothing of the land or the kerb stands between the two.
        func reaches(_ x: Double, _ y: Double, _ z: Double) -> Bool {
            guard sunY > 0 else { return true }
            if kerbStands(x, y, z) { return false }
            // In half metres from here on.
            let reach = (WorldLand.sunDistance - (x * sunX + y * sunY)) * 2
            guard reach > 0 else { return true }
            let (px, py, pz) = (x * 2, y * 2, z * 2)
            var i = Int(px)
            if Double(i) > px { i -= 1 }
            var j = Int(py)
            if Double(j) > py { j -= 1 }
            var k = Int(pz)
            if Double(k) > pz { k -= 1 }
            let si = sunX > 0 ? 1 : -1
            let sk = sunZ > 0 ? 1 : -1
            let dx = sunX != 0 ? abs(1 / sunX) : Double.infinity
            let dy = 1 / sunY
            let dz = sunZ != 0 ? abs(1 / sunZ) : Double.infinity
            var tx = sunX != 0 ? (Double(sunX > 0 ? i + 1 : i) - px) / sunX : Double.infinity
            var ty = (Double(j + 1) - py) / sunY
            var tz = sunZ != 0 ? (Double(sunZ > 0 ? k + 1 : k) - pz) / sunZ : Double.infinity
            // How far along the loop the place is, in half metres from 0 up to 768.
            var a = (-k - 1) % 768
            if a < 0 { a += 768 }
            while true {
                if i < -168 || i >= 168 || j >= highest { return true }
                if j < Int(tops[i + 168 + a * 336]) {
                    if i >= -32 && i < 32 {
                        if j >= -32 && cubes[i + 32 + (j + 32) * 64 + a * 4864] != 0 { return false }
                    } else if i < 0 {
                        if j >= -32 && cubes[WorldLand.leftStart + ((i + 168) >> 1) + ((j + 32) >> 1) * 68 + (a >> 1) * 5168] != 0 {
                            return false
                        }
                    } else if j >= -48 && cubes[WorldLand.rightStart + ((i - 32) >> 1) + ((j + 48) >> 1) * 68 + (a >> 1) * 3128] != 0 {
                        return false
                    }
                }
                let t: Double
                if tx <= ty && tx <= tz {
                    t = tx
                    tx += dx
                    i += si
                } else if ty <= tz {
                    t = ty
                    ty += dy
                    j += 1
                } else {
                    t = tz
                    tz += dz
                    k += sk
                    a -= sk
                    if a < 0 { a += 768 } else if a >= 768 { a -= 768 }
                }
                if t > reach { return true }
            }
        }

        /// Whether the sun reaches a place just off a face that looks a given way.
        func reaches(_ x: Float, _ y: Float, _ z: Float, off nx: Float, _ ny: Float, _ nz: Float) -> Bool {
            let nudge = Double(WorldLand.nudge)
            return reaches(
                Double(x) + (Double(nx) + sunX) * nudge, Double(y) + (Double(ny) + sunY) * nudge,
                Double(z) + (Double(nz) + sunZ) * nudge)
        }
    }

    private func withCaster<Result>(_ body: (Caster) -> Result) -> Result {
        cubes.withUnsafeBufferPointer { cubes in
            tops.withUnsafeBufferPointer { tops in
                body(Caster(
                    cubes: cubes.baseAddress!, tops: tops.baseAddress!, highest: highest, sunX: sun.x, sunY: sun.y,
                    sunZ: sun.z))
            }
        }
    }

    /// Whether the sun reaches a place: whether nothing of the land or the kerb stands between the two.
    public func sunReaches(_ point: SIMD3<Float>) -> Bool {
        withCaster { $0.reaches(Double(point.x), Double(point.y), Double(point.z)) }
    }

    /// Whether the sun reaches a place on a face that looks a given way. The light is looked for
    /// a little off the face, so that the face is not in its own way. This is what every shadow
    /// here is worked out with.
    public func sunReaches(_ point: SIMD3<Float>, off normal: SIMD3<Float>) -> Bool {
        withCaster { $0.reaches(point.x, point.y, point.z, off: normal.x, normal.y, normal.z) }
    }

    /// Works out how much of the sun each corner of a mesh has lost. A face that looks away from
    /// the sun takes none of it anyway, and is left as it is.
    ///
    /// - Parameters:
    ///   - offset: Where the mesh is in the land. See `offset(chunk:)`.
    ///   - strip: The strip of land the mesh is of, if it is. Its corners are then on the
    ///     corners of the strip's cubes, and a corner that many faces share is worked out once.
    ///   - floor: The lowest height the sun is asked for at. A corner below it is taken to be at
    ///     it: what stands a little way into the ground is not in the ground's shadow.
    public func shade(
        _ mesh: inout VoxelMesh, at offset: SIMD3<Float>, strip: WorldStrip? = nil, notBelow floor: Float = -.infinity
    ) {
        let (sunX, sunY, sunZ) = (Float(sun.x), Float(sun.y), Float(sun.z))
        let count = mesh.positions.count
        var shadows = [Float](repeating: 0, count: count)
        // For each corner of the strip's cubes and each of the six ways a face can look: 0 when
        // not yet known, 1 in the sun, 2 in shadow.
        let (wide, high, long) = strip.map { ($0.nx + 1, $0.ny + 1, $0.nz + 1) } ?? (0, 0, 0)
        var known = [UInt8](repeating: 0, count: wide * high * long * 6)
        let origin = strip?.origin ?? .zero
        let size = strip?.cubeSize ?? 1
        withCaster { caster in
            mesh.positions.withUnsafeBufferPointer { positions in
                mesh.normals.withUnsafeBufferPointer { normals in
                    for corner in 0..<count {
                        let n = normals[corner]
                        let (nx, ny, nz) = (n.x, n.y, n.z)
                        guard nx * sunX + ny * sunY + nz * sunZ > 0.001 else { continue }
                        let p = positions[corner]
                        let (x, y, z) = (p.x, p.y, p.z)
                        var at = -1
                        if strip != nil {
                            let cx = Int(((x - origin.x) / size).rounded())
                            let cy = Int(((y - origin.y) / size).rounded())
                            let cz = Int(((z - origin.z) / size).rounded())
                            let side = nx > 0.5 ? 0 : nx < -0.5 ? 1 : ny > 0.5 ? 2 : ny < -0.5 ? 3 : nz > 0.5 ? 4 : 5
                            if cx >= 0 && cx < wide && cy >= 0 && cy < high && cz >= 0 && cz < long {
                                at = (cx + cy * wide + cz * wide * high) * 6 + side
                            }
                        }
                        if at >= 0 && known[at] != 0 {
                            shadows[corner] = known[at] == 2 ? 1 : 0
                            continue
                        }
                        let lit = caster.reaches(x + offset.x, max(y, floor) + offset.y, z + offset.z, off: nx, ny, nz)
                        shadows[corner] = lit ? 0 : 1
                        if at >= 0 { known[at] = lit ? 1 : 2 }
                    }
                }
            }
        }
        mesh.shadows = shadows
    }

    // MARK: The land with its shadows

    /// How many pixels each way the picture of the ground has for a cube's top. The first and the
    /// last are on the cube's edges, so a shadow is drawn to an eighth of a metre.
    public static let groundTile = 5

    /// What to draw of a chunk, with its shadows: the ground beside the road, and then the rest of
    /// the middle strip, the left strip and the right strip. This is the slow part of making a world.
    ///
    /// - Parameter swatches: The land's picture. See `World.landSwatches`.
    public func pieces(chunk: Int, swatches: VoxelSwatches) -> [WorldPiece] {
        let offset = WorldLand.offset(chunk: chunk)
        var pieces: [WorldPiece] = []
        for strip in WorldStrip.allCases {
            var mesh = world.mesh(grid(chunk: chunk, strip: strip), chunk: chunk, strip: strip)
            if strip == .centre {
                let (ground, rest) = ground(of: mesh, at: offset)
                pieces.append(ground)
                mesh = rest
            }
            shade(&mesh, at: offset, strip: strip)
            pieces.append(WorldPiece(mesh, swatches))
        }
        return pieces
    }

    /// Takes the ground out of the middle strip's mesh and paints a picture for it.
    ///
    /// The ground is the lowest face that looks up in each column of cubes: the road, the grass,
    /// the top of a tuft. Shadows fall across it in shapes finer than a cube, so a colour at each
    /// corner is not enough. Its picture has a small square of pixels for each cube, side by side
    /// as the cubes are, each pixel lit or in shadow by where it is.
    func ground(of mesh: VoxelMesh, at offset: SIMD3<Float>) -> (ground: WorldPiece, rest: VoxelMesh) {
        let strip = WorldStrip.centre
        let size = strip.cubeSize
        let origin = strip.origin
        let columns = strip.nx - 2
        let rows = strip.nz - 2
        let tile = WorldLand.groundTile
        let steps = tile - 1

        // The lowest face that looks up in each column.
        var lowest = [Int](repeating: -1, count: columns * rows)
        func column(_ face: Int) -> (Int, SIMD3<Float>)? {
            let first = face * 4
            guard mesh.normals[first].y > 0.5 else { return nil }
            var corner = mesh.positions[first]
            for other in 1..<4 {
                corner.x = min(corner.x, mesh.positions[first + other].x)
                corner.z = min(corner.z, mesh.positions[first + other].z)
            }
            let x = Int(((corner.x - origin.x) / size).rounded()) - 1
            let z = Int(((corner.z - origin.z) / size).rounded()) - 1
            guard x >= 0, x < columns, z >= 0, z < rows else { return nil }
            return (x + z * columns, corner)
        }
        for face in 0..<mesh.faces {
            guard let (at, corner) = column(face) else { continue }
            if lowest[at] < 0 || corner.y < mesh.positions[lowest[at] * 4].y { lowest[at] = face }
        }

        let width = columns * tile
        let half = rows * tile
        var pixels = [UInt8](repeating: 255, count: width * half * 2 * 4)
        var ground = VoxelMesh()
        var places: [SIMD2<Float>] = []
        var rest = VoxelMesh()
        let light = world.look.light
        let palette = world.look.palette.map(\.linear)
        let up = SIMD3<Float>(0, 1, 0)

        // Whether the sun reaches each place a pixel is at, kept so that the pixels cubes share
        // along their edges are worked out once: the height it was asked at, and the answer.
        let across = columns * steps + 1
        var askedAt = [Float](repeating: .nan, count: across * (rows * steps + 1))
        var answer = [Bool](repeating: false, count: across * (rows * steps + 1))

        withCaster { caster in
            func sunny(_ x: Int, _ z: Int, a: Int, b: Int, corner: SIMD3<Float>) -> Bool {
                let at = x * steps + a + (z * steps + b) * across
                if askedAt[at] == corner.y { return answer[at] }
                let lit = caster.reaches(
                    corner.x + Float(a) / Float(steps) * size + offset.x, corner.y + offset.y,
                    corner.z + Float(b) / Float(steps) * size + offset.z, off: 0, 1, 0)
                askedAt[at] = corner.y
                answer[at] = lit
                return lit
            }
            for face in 0..<mesh.faces {
                let first = face * 4
                let found = column(face)
                let isGround = found.map { lowest[$0.0] == face } ?? false
                // The face goes to one mesh or the other as it is.
                var taken = VoxelMesh()
                for corner in first..<(first + 4) {
                    taken.positions.append(mesh.positions[corner])
                    taken.normals.append(mesh.normals[corner])
                    taken.colors.append(mesh.colors[corner])
                    taken.slots.append(mesh.slots[corner])
                    taken.occlusion.append(mesh.occlusion[corner])
                    taken.shades.append(mesh.shades[corner])
                    taken.shadows.append(0)
                }
                taken.indices = mesh.indices[(face * 6)..<(face * 6 + 6)].map { $0 - UInt32(first) }
                guard isGround, let (at, corner) = found else {
                    rest.append(taken)
                    continue
                }
                ground.append(taken)

                let (x, z) = (at % columns, at / columns)
                // How much light each corner keeps, by which corner of the square it is.
                var keeps = [Float](repeating: 1, count: 4)
                for own in first..<(first + 4) {
                    let p = ((mesh.positions[own].x - corner.x) / size).rounded()
                    let q = ((mesh.positions[own].z - corner.z) / size).rounded()
                    keeps[Int(p) + Int(q) * 2] = voxelOcclusion[Int(mesh.occlusion[own])]
                    places.append(SIMD2(
                        (Float(x * tile) + 0.5 + p * Float(steps)) / Float(width),
                        (Float(z * tile) + 0.5 + q * Float(steps)) / Float(half * 2)))
                }

                // The sun at the square's corners, the middles of its edges and its middle. If
                // they agree the whole square is taken to be the same, and the rest is not asked.
                var sunlit = [Bool](repeating: false, count: tile * tile)
                var first9 = 0
                for b in stride(from: 0, through: steps, by: steps / 2) {
                    for a in stride(from: 0, through: steps, by: steps / 2) {
                        let lit = sunny(x, z, a: a, b: b, corner: corner)
                        sunlit[a + b * tile] = lit
                        first9 += lit ? 1 : 0
                    }
                }
                if first9 == 0 || first9 == 9 {
                    for index in sunlit.indices { sunlit[index] = first9 == 9 }
                } else {
                    for b in 0..<tile {
                        for a in 0..<tile where a % (steps / 2) != 0 || b % (steps / 2) != 0 {
                            sunlit[a + b * tile] = sunny(x, z, a: a, b: b, corner: corner)
                        }
                    }
                }

                let colour = palette[Int(mesh.slots[first])]
                let shade = mesh.shades[first]
                let even = keeps[0] == keeps[1] && keeps[1] == keeps[2] && keeps[2] == keeps[3]
                func shown(keeping keep: Float, sunlit: Bool) -> (UInt8, UInt8, UInt8) {
                    let scaled = colour * (shade * keep)
                    let own = SIMD3<Float>(min(1, scaled.x), min(1, scaled.y), min(1, scaled.z))
                    let shown = light.shown(light.lit(own, normal: up, sunlight: sunlit ? 1 : 0))
                    return (UInt8((shown.x * 255).rounded()), UInt8((shown.y * 255).rounded()), UInt8((shown.z * 255).rounded()))
                }
                // A square with no darker corners has two colours at most.
                let bright = even ? shown(keeping: keeps[0], sunlit: true) : (0, 0, 0)
                let dim = even && first9 < 9 ? shown(keeping: keeps[0], sunlit: false) : (0, 0, 0)
                for b in 0..<tile {
                    for a in 0..<tile {
                        let lit = sunlit[a + b * tile]
                        var colour = lit ? bright : dim
                        if !even {
                            let p = Float(a) / Float(steps)
                            let q = Float(b) / Float(steps)
                            let near = keeps[0] + (keeps[1] - keeps[0]) * p
                            let far = keeps[2] + (keeps[3] - keeps[2]) * p
                            colour = shown(keeping: near + (far - near) * q, sunlit: lit)
                        }
                        let row = z * tile + b
                        for line in [row, half * 2 - 1 - row] {
                            let pixel = (x * tile + a + line * width) * 4
                            pixels[pixel] = colour.0
                            pixels[pixel + 1] = colour.1
                            pixels[pixel + 2] = colour.2
                        }
                    }
                }
            }
        }
        let picture = WorldPicture(width: width, height: half * 2, pixels: pixels)
        return (WorldPiece(ground, picture: picture, places: places), rest)
    }

    // MARK: The kerb

    /// The kerb beside a chunk, with its shadows, where the chunk's meshes are: the cream blocks
    /// as one mesh, and each pair of blocks in the zone's colour as a mesh of its own, the first
    /// pair at the chunk's start. A pair is a mesh of its own because it changes colour by itself.
    public func kerbs(chunk: Int) -> (cream: VoxelMesh, zone: [VoxelMesh]) {
        let offset = WorldLand.offset(chunk: chunk)
        var (cream, zone) = WorldLand.plainKerbs()
        // The blocks stand a few centimetres into the road, and are lit from the road up.
        shade(&cream, at: offset, notBelow: 0)
        for pair in zone.indices {
            shade(&zone[pair], at: offset, notBelow: 0)
        }
        return (cream, zone)
    }

    /// The kerb beside any chunk with no shadows on it.
    public static func plainKerbs() -> (cream: VoxelMesh, zone: [VoxelMesh]) {
        var cream = VoxelMesh()
        var zone: [VoxelMesh] = []
        for pair in 0..<WorldKerbs.pairsInChunk {
            var blocks = VoxelMesh()
            let marked = WorldKerbs.isZonePair(pair)
            for side: Float in [-1, 1] {
                blocks.append(voxelBox(
                    size: WorldKerbs.size, centre: SIMD3(side * 3.75, 0.14, WorldKerbs.pairZ(pair)),
                    color: marked ? WorldLook.zoneMarker : WorldLook.cream.linear))
            }
            if marked {
                zone.append(blocks)
            } else {
                cream.append(blocks)
            }
        }
        return (cream, zone)
    }

    // MARK: The sun on the road

    /// How much of the sun reaches the road and a rider on it, all along the loop. What moves
    /// over the road is lit by this: a rider under a tree is darker, and throws no shadow.
    public func roadSun() -> WorldRoadSun {
        let columns = WorldRoadSun.columns
        let rows = WorldRoadSun.rows
        var ground = [UInt8](repeating: 0, count: columns * rows)
        var rider = [UInt8](repeating: 0, count: columns * rows)
        withCaster { caster in
            for row in 0..<rows {
                for column in 0..<columns {
                    let x = -WorldRoadSun.reach + Float(column) * WorldRoadSun.step
                    let z = -Float(row) * WorldRoadSun.step
                    ground[column + row * columns] = caster.reaches(x, 0, z, off: 0, 1, 0) ? 1 : 0
                    rider[column + row * columns] = caster.reaches(Double(x), Double(WorldRoadSun.riderHeight), Double(z)) ? 1 : 0
                }
            }
        }
        return WorldRoadSun(ground: ground, rider: rider)
    }

    // MARK: The arch's shadow

    /// The shadow the arch throws on the road, as flat squares on the road, with the arch at
    /// z = 0. Where the land already shades the road there are none, so that no place is shaded twice.
    ///
    /// - Parameter along: How far along the loop the arch stands.
    public func archShadow(at along: Double) -> VoxelMesh {
        var mesh = VoxelMesh()
        guard sun.y > 0 else { return mesh }
        let size: Float = 0.125
        let towards = SIMD3<Float>(Float(sun.x), Float(sun.y), Float(sun.z))
        // The arch's two pillars and its bar. See `WorldArch.grid`.
        let boxes: [(SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3(-5.5, 0, -0.5), SIMD3(-4.5, 7, 0.5)), (SIMD3(4.5, 0, -0.5), SIMD3(5.5, 7, 0.5)),
            (SIMD3(-5.5, 5.5, -0.5), SIMD3(5.5, 7, 0.5)),
        ]
        func archStands(before start: SIMD3<Float>) -> Bool {
            for (low, high) in boxes {
                var from: Float = 0
                var to = Float.infinity
                for axis in 0..<3 {
                    guard towards[axis] != 0 else {
                        if start[axis] < low[axis] || start[axis] > high[axis] { to = -1 }
                        continue
                    }
                    let a = (low[axis] - start[axis]) / towards[axis]
                    let b = (high[axis] - start[axis]) / towards[axis]
                    from = max(from, min(a, b))
                    to = min(to, max(a, b))
                }
                if from < to { return true }
            }
            return false
        }
        // The top of the arch throws its shadow this far along the road.
        let thrown = -towards.z / towards.y * 7
        let firstRow = Int(((min(0, thrown) - 1) / size).rounded(.down))
        let lastRow = Int(((max(0, thrown) + 1) / size).rounded(.up))
        let columns = Int(9 / size)
        let land = Float(-(along.truncatingRemainder(dividingBy: World.loop)))
        for row in firstRow..<lastRow {
            let z = (Float(row) + 0.5) * size
            var begun: Int?
            for column in 0...columns {
                let x = -4.5 + (Float(column) + 0.5) * size
                let dark = column < columns && archStands(before: SIMD3(x, WorldLand.nudge, z))
                    && sunReaches(SIMD3(x, 0, z + land), off: SIMD3(0, 1, 0))
                if dark {
                    begun = begun ?? column
                } else if let from = begun {
                    // A run of squares in shadow becomes one long square.
                    let first = UInt32(mesh.positions.count)
                    let (x0, x1) = (-4.5 + Float(from) * size, -4.5 + Float(column) * size)
                    let (z0, z1) = (Float(row) * size, Float(row + 1) * size)
                    for corner in [SIMD3(x0, 0, z0), SIMD3(x0, 0, z1), SIMD3(x1, 0, z1), SIMD3(x1, 0, z0)] {
                        mesh.positions.append(corner)
                        mesh.normals.append(SIMD3(0, 1, 0))
                        mesh.colors.append(.zero)
                        mesh.slots.append(1)
                        mesh.occlusion.append(3)
                        mesh.shades.append(1)
                        mesh.shadows.append(1)
                    }
                    mesh.indices += [first, first + 1, first + 2, first, first + 2, first + 3]
                    begun = nil
                }
            }
        }
        return mesh
    }
}

extension WorldLand: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// A land is millions of cubes. Written out, it is only said which world it is of.
    public var description: String { "WorldLand(\(world.theme.rawValue))" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["theme": world.theme.rawValue]) }
}

extension WorldKerbs {
    /// How many pairs of blocks stand beside a chunk, and how many of them are in the zone's colour.
    public static let pairsInChunk = Int(World.chunkLength / spacing)
    public static let zonePairsInChunk = pairsInChunk / 2

    /// Where along z a pair of blocks stands beside a chunk, the chunk's start being at z = 0.
    /// The kerb does not move over the land: a block stands at every 2 m of the loop.
    public static func pairZ(_ pair: Int) -> Float {
        -Float(pair) * spacing
    }

    /// Whether a pair beside a chunk is in the zone's colour: every other pair, from the first.
    public static func isZonePair(_ pair: Int) -> Bool {
        pair % 2 == 0
    }

    /// The picture of the cream blocks' colours, with their shadows.
    public static func creamSwatches(light: WorldLight) -> VoxelSwatches {
        VoxelSwatches(palette: [.zero, WorldLook.cream.linear], jitter: 0, light: light, shadows: true)
    }

    /// The picture of the colours of the blocks in a zone's colour, with their shadows.
    public static func zoneSwatches(zone: VoxelColor, light: WorldLight) -> VoxelSwatches {
        VoxelSwatches(
            palette: [.zero, WorldLook.zoneMarker], jitter: 0, light: light, zone: zone.linear, shadows: true)
    }
}

/// How much of the sun reaches the road, and a rider on it, at every half metre of the loop.
public struct WorldRoadSun: Sendable {
    /// From one place it is known at to the next, in metres.
    public static let step: Float = 0.5
    /// How far to either side of the centre line it is known.
    public static let reach: Float = 4.5
    /// The height a rider is taken to be lit at.
    public static let riderHeight: Float = 1.1

    static let columns = Int(reach * 2 / step) + 1
    static let rows = Int(World.length / step)

    let ground: [UInt8]
    let rider: [UInt8]

    /// How much of the sun reaches the road at a place, from 0 to 1.
    ///
    /// - Parameters:
    ///   - x: Metres to the right of the centre line.
    ///   - along: Metres along the loop, or the distance ridden: the land repeats.
    public func onRoad(x: Float, along: Double) -> Float {
        read(ground, x: x, along: along)
    }

    /// How much of the sun reaches a rider at a place, from 0 to 1.
    public func onRider(x: Float, along: Double) -> Float {
        read(rider, x: x, along: along)
    }

    private func read(_ values: [UInt8], x: Float, along: Double) -> Float {
        let columns = WorldRoadSun.columns
        let rows = WorldRoadSun.rows
        let across = min(Float(columns - 1), max(0, (x + WorldRoadSun.reach) / WorldRoadSun.step))
        let loop = Double(World.length)
        let forward = Float((along.truncatingRemainder(dividingBy: loop) + loop).truncatingRemainder(dividingBy: loop))
            / WorldRoadSun.step
        let c0 = min(columns - 1, Int(across))
        let c1 = min(columns - 1, c0 + 1)
        let r0 = Int(forward) % rows
        let r1 = (r0 + 1) % rows
        let tc = across - Float(c0)
        let tr = forward - forward.rounded(.down)
        func value(_ c: Int, _ r: Int) -> Float { Float(values[c + r * columns]) }
        let near = value(c0, r0) + (value(c1, r0) - value(c0, r0)) * tc
        let far = value(c0, r1) + (value(c1, r1) - value(c0, r1)) * tc
        return near + (far - near) * tr
    }
}

// MARK: - The shadow of what moves

/// How to lay something flat on the road as its own shadow.
///
/// A shadow on flat ground is the thing itself, pushed over along the sun's rays until it lies
/// down. A renderer that can only turn, stretch and move a thing can still do that, in three
/// steps: a turn, a stretch along three axes, and another turn. This gives the three.
public struct ShadowFlattening: Equatable, Sendable {
    /// The last turn. Its position is not used.
    public let outer: RiderPlacement
    /// The stretch, along x, y and z.
    public let scale: SIMD3<Float>
    /// The first turn.
    public let inner: RiderPlacement

    /// - Parameters:
    ///   - sun: Towards the sun.
    ///   - thickness: How much of its height the thing keeps. It cannot be nothing: the parts of
    ///     the shadow have to lie in some order for a renderer to draw each place once.
    public init(sun: SIMD3<Float>, thickness: Float = 0.01) {
        let level = (sun.x * sun.x + sun.z * sun.z).squareRoot()
        guard level > 1e-6, sun.y > 1e-6 else {
            outer = RiderPlacement()
            scale = SIMD3(1, thickness, 1)
            inner = RiderPlacement()
            return
        }
        // Along the way the shadow falls, up, and across.
        let e1 = SIMD3<Float>(-sun.x / level, 0, -sun.z / level)
        let e2 = SIMD3<Float>(0, 1, 0)
        let e3 = SIMD3<Float>(-e1.z, 0, e1.x)
        // A point a metre up lands this far along.
        let c = Double(level / sun.y)
        let thin = Double(thickness)
        // In the plane of e1 and e2 the push is (a, b) -> (a + c b, thin b). As two turns and a
        // stretch: the first turn is to the directions the push stretches most and least, the
        // stretch is by how much, and the second turn is to where those two directions land.
        let turn = 0.5 * atan2(2 * c, 1 - (c * c + thin * thin))
        let (v1x, v1y) = (cos(turn), sin(turn))
        let (b1x, b1y) = (v1x + c * v1y, thin * v1y)
        let s1 = (b1x * b1x + b1y * b1y).squareRoot()
        // The push keeps `thin` of every area, so the other stretch is what is left of that.
        let s2 = thin / s1
        let (u1x, u1y) = (Float(b1x / s1), Float(b1y / s1))
        outer = RiderPlacement(x: e1 * u1x + e2 * u1y, y: e1 * -u1y + e2 * u1x, z: e3)
        scale = SIMD3(Float(s1), Float(s2), 1)
        let w1 = e1 * Float(v1x) + e2 * Float(v1y)
        let w2 = e1 * Float(-v1y) + e2 * Float(v1x)
        inner = RiderPlacement(x: SIMD3(w1.x, w2.x, e3.x), y: SIMD3(w1.y, w2.y, e3.y), z: SIMD3(w1.z, w2.z, e3.z))
    }

    /// Where a point of the thing is in its shadow, the thing standing on the road at the origin.
    public func point(_ p: SIMD3<Float>) -> SIMD3<Float> {
        outer.turned(inner.turned(p) * scale)
    }
}

extension World {
    /// How much a shadow laid on the road hides of it: black at this opacity over the road in
    /// the sun is the road in shadow. It is right for the road and near enough for the lines on it.
    public var shadowOpacity: Float {
        let light = look.light
        let road = look.palette[Int(WorldMaterial.road.rawValue) + 1].linear
        let up = SIMD3<Float>(0, 1, 0)
        func seen(_ sunlight: Float) -> Float {
            let shown = light.shown(light.lit(road, normal: up, sunlight: sunlight))
            let linear = VoxelColor.linear(shown)
            return (linear.x + linear.y + linear.z) / 3
        }
        let sunny = seen(1)
        return sunny > 0 ? min(1, max(0, 1 - seen(0) / sunny)) : 0
    }
}

extension VoxelColor {
    /// A colour written as sRGB from 0 to 1, in linear light.
    public static func linear(_ srgb: SIMD3<Float>) -> SIMD3<Float> {
        func curve(_ v: Float) -> Float {
            v < 0.04045 ? v * 0.0773993808 : pow((v + 0.055) / 1.055, 2.4)
        }
        return SIMD3(curve(srgb.x), curve(srgb.y), curve(srgb.z))
    }
}
