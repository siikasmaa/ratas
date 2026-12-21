// The world the rider rides through: a road with ground, trees, rocks and
// houses along it, mountains behind and clouds above. See "The look" in
// docs/cycling-app.md.
//
// It is the canvas engine's world, cube for cube. The same hash and the same
// noise are worked in the same order and in the same 64-bit arithmetic, so a
// grid here holds what the canvas's grid holds. Nothing is random at run time:
// a theme always gives the same world.
//
// The frame is the engine's. x is to the rider's right, y is up, and the rider
// looks down -z. The land is a loop 384 m long. A place on it is given by how
// far along the loop it is, and when the rider has ridden `distance` metres a
// point at `along` is at z = -(along - distance), a whole loop added or taken
// away. `distance` counts from the start of the loop. The canvas begins a ride
// `World.rideStart` metres along it, so its first picture is not of along 0.

import Foundation

// MARK: - The engine's arithmetic

/// To the nearest whole number, a half going up, as JavaScript rounds.
func roundHalfUp(_ x: Double) -> Double {
    let up = x.rounded(.up)
    return up - 0.5 > x ? up - 1 : up
}

/// The whole part as 32 bits, as JavaScript's `|0` takes it. A number too
/// large to be a place in the world gives 0.
func wholePart(_ x: Double) -> Int32 {
    guard x.isFinite, abs(x) < 9e18 else { return 0 }
    return Int32(truncatingIfNeeded: Int64(x))
}

/// The length of a vector, summed the way the engine's JavaScript runtime sums
/// it, so that a cube on the very edge of a shape falls on the same side.
func hypotenuse(_ x: Double, _ y: Double, _ z: Double) -> Double {
    let ax = abs(x), ay = abs(y), az = abs(z)
    let largest = max(ax, max(ay, az))
    guard largest > 0 else { return 0 }
    var sum = 0.0
    var lost = 0.0
    var part = ax / largest
    var term = part * part - lost
    var next = sum + term
    lost = (next - sum) - term
    sum = next
    part = ay / largest
    term = part * part - lost
    next = sum + term
    lost = (next - sum) - term
    sum = next
    part = az / largest
    term = part * part - lost
    next = sum + term
    sum = next
    return sum.squareRoot() * largest
}

/// The length of a vector in the plane, which the runtime sums over two parts only.
func hypotenuse(_ x: Double, _ y: Double) -> Double {
    let ax = abs(x), ay = abs(y)
    let largest = max(ax, ay)
    guard largest > 0 else { return 0 }
    var part = ax / largest
    var term = part * part
    let sum = 0.0 + term
    let lost = (sum - 0.0) - term
    part = ay / largest
    term = part * part - lost
    return (sum + term).squareRoot() * largest
}

/// From 0 at `from` to 1 at `to`, eased at both ends.
func worldEase(_ from: Double, _ to: Double, _ x: Double) -> Double {
    let n = min(1, max(0, (x - from) / (to - from)))
    return n * n * (3 - 2 * n)
}

/// Smooth noise from 0 up to 1 over the land. It repeats every loop, so the
/// end of the loop meets its start.
///
/// - Parameters:
///   - cell: The size of a patch in metres. It has to divide the loop.
func worldNoise(_ x: Double, _ along: Double, cell: Double, seed: Int32) -> Double {
    let wrap = World.loop / cell
    let across = x / cell
    let forward = (along.truncatingRemainder(dividingBy: World.loop) + World.loop).truncatingRemainder(dividingBy: World.loop) / cell
    let o = across.rounded(.down)
    let l = forward.rounded(.down)
    let c = worldEase(0, 1, across - o)
    let u = worldEase(0, 1, forward - l)
    let left = wholePart(o)
    let right = wholePart(o + 1)
    let near = wholePart(l.truncatingRemainder(dividingBy: wrap))
    let far = wholePart((l + 1).truncatingRemainder(dividingBy: wrap))
    let a = voxelHash(left, near, seed)
    let b = voxelHash(right, near, seed)
    let d = voxelHash(left, far, seed)
    let e = voxelHash(right, far, seed)
    let first = a + (b - a) * c
    let second = d + (e - d) * c
    return first + (second - first) * u
}

// MARK: - The strips of a chunk

/// A chunk of land is three strips side by side: small cubes near the road and
/// large ones beyond.
public enum WorldStrip: Int, CaseIterable, Sendable {
    /// Within 16 m of the centre line, in cubes of half a metre.
    case centre
    /// From 16 to 84 m to the left, in cubes of a metre.
    case left
    /// From 16 to 84 m to the right, in cubes of a metre.
    case right

    var x0: Double { self == .centre ? -16 : self == .left ? -84 : 16 }
    var x1: Double { self == .centre ? 16 : self == .left ? -16 : 84 }
    var y0: Double { self == .right ? -24 : -16 }
    var y1: Double { self == .left ? 60 : 22 }
    var cube: Double { self == .centre ? 0.5 : 1 }

    /// The edge of a cube in metres.
    public var cubeSize: Float { Float(cube) }
    /// How far across the strip reaches, in metres.
    public var across: ClosedRange<Float> { Float(x0)...Float(x1) }
    /// The lowest and the highest a cube of it can be, in metres.
    public var heights: ClosedRange<Float> { Float(y0)...Float(y1) }

    /// How many cells its grid has across, with one beyond each edge that is left empty.
    public var nx: Int { Int(roundHalfUp((x1 - x0) / cube)) + 2 }
    /// How many cells its grid has upwards.
    public var ny: Int { Int(roundHalfUp((y1 - y0) / cube)) }
    /// How many cells its grid has along the road, with one beyond each end that
    /// holds the next chunk's cubes, so that no face is drawn where two chunks meet.
    public var nz: Int { Int(World.span / cube) + 2 }

    /// Where the corner of cell 0, 0, 0 is, with the chunk's start at z = 0 and its end at z = -48.
    public var origin: SIMD3<Float> {
        SIMD3(Float(x0 - cube), Float(y0), Float(-World.span - cube))
    }

    /// The strip a place across the road is in.
    public init(x: Float) {
        self = x < -16 ? .left : x < 16 ? .centre : .right
    }
}

// MARK: - Trees, rocks and houses

/// Something that stands on the land and is stamped into its cubes.
struct WorldThing: Sendable {
    enum Kind: Sendable {
        case pine, leafTree, rock, house
    }

    var kind: Kind
    var x: Double
    /// How far along the loop it stands.
    var along: Double
    /// How far from its middle its cubes can be, sideways.
    var reach: Double
    /// How far up its cubes can be.
    var height: Double
    /// A tree's height, or a rock's radius.
    var size: Double
    /// The height of its foot.
    var y: Double

    /// What it puts at a place measured from its foot, or 0 for nothing.
    func cell(_ dx: Double, _ dy: Double, _ dz: Double, chance: Double, alpine: Bool) -> UInt8 {
        switch kind {
        case .pine:
            let out = hypotenuse(dx, dz)
            let up = dy / size
            if up < 0.16 { return out < 0.45 ? WorldMaterial.trunk.rawValue : 0 }
            // The cone comes in tiers, each wider at its foot.
            let tier = 1 - (up * 5.2).truncatingRemainder(dividingBy: 1) * 0.42
            let wide = (1 - up) * size * 0.31 * tier + 0.28
            return out < wide + (chance - 0.5) * 0.5 ? WorldMaterial.pine.rawValue + UInt8(chance * 3) : 0
        case .leafTree:
            let out = hypotenuse(dx, dz)
            if dy < size * 0.42 && out < 0.4 {
                return alpine || chance > 0.25 ? WorldMaterial.birch.rawValue : WorldMaterial.trunk.rawValue
            }
            // The crown is two balls, the second lower and to one side.
            let up = dy - size * 0.66
            let first = hypotenuse(dx, up * 0.95, dz)
            let second = hypotenuse(dx - size * 0.14, up + size * 0.12, dz + size * 0.1)
            let inside = first < size * 0.27 + (chance - 0.5) * 0.7 || second < size * 0.2 + (chance - 0.5) * 0.6
            return inside ? WorldMaterial.leaf.rawValue + UInt8(chance * 3) : 0
        case .rock:
            let inside = hypotenuse(dx, dy * 1.2, dz * 0.85) < size + (chance - 0.5) * 0.4
            return inside ? WorldMaterial.rock.rawValue + (chance > 0.5 ? 1 : 0) : 0
        case .house:
            let across = abs(dx)
            let forward = abs(dz)
            if dy < 5 {
                if across > 3.1 || forward > 4.1 { return 0 }
                let bay = forward.truncatingRemainder(dividingBy: 2.6)
                if dy > 2.2 && dy < 3.6 && bay > 0.9 && bay < 2 && across > 2.5 { return WorldMaterial.window.rawValue }
                return dy < 0.9 ? WorldMaterial.wall.rawValue : WorldMaterial.house.rawValue
            }
            return forward < 4.8 && across < 3.9 - (dy - 5) * 0.95 ? WorldMaterial.roof.rawValue : 0
        }
    }
}

// MARK: - The water

/// The flat sheet of water beside and beyond the land. It does not move with
/// the land, and it is bent with the road.
public struct WorldWater: Equatable, Sendable {
    /// Its height in metres.
    public var level: Float
    /// Its colour.
    public var color: VoxelColor

    /// Its far left corner. The sheet is 1000 m across and 900 m long, from
    /// 850 m ahead of the rider to 50 m behind.
    public var min: SIMD3<Float> { SIMD3(-500, level, -850) }
    /// Its near right corner, behind the rider.
    public var max: SIMD3<Float> { SIMD3(500, level, 50) }

    /// How many squares it is cut into across and along, so that it can bend.
    public static let columns = 60
    public static let rows = 120
    /// How rough and how like metal its surface is, from 0 to 1.
    public static let roughness: Float = 0.28
    public static let metalness: Float = 0.05
}

// MARK: - The world

/// One of the three worlds: its land, its mountains and its water.
public struct World: Sendable {
    /// The length of the loop in metres. The land repeats after it.
    public static let length: Float = 384
    /// The loop is built in this many chunks, each this long.
    public static let chunkCount = 8
    public static let chunkLength: Float = 48
    /// The height the land is taken to meet the water at. Ground within 0.9 m
    /// above it is sand, and nothing grows within a metre of it.
    public static let shoreLevel: Float = -5.6
    /// A chunk that starts this far ahead or further casts no shadow.
    public static let shadowReach: Float = 100
    /// How far along the loop the canvas begins a ride, unless a scene says
    /// otherwise. A ride that is to look like the canvas's starts with this as
    /// its distance ridden.
    public static let rideStart: Double = 30

    static let loop: Double = 384
    static let span: Double = 48
    static let shore: Double = -5.6

    public let theme: WorldTheme
    public let look: WorldLook
    private(set) var things: [WorldThing] = []
    private let alpine: Bool
    private let rise: Double
    private let drop: Double

    public init(theme: WorldTheme) {
        self.theme = theme
        look = WorldLook.of(theme)
        alpine = theme == .alpine
        rise = look.rise
        drop = look.drop
        things = scatter()
    }

    /// The height of the water. It is lower in the mountains.
    public var waterLevel: Float { theme == .alpine ? -15 : World.shoreLevel }
    /// The sheet of water.
    public var water: WorldWater { WorldWater(level: waterLevel, color: look.water) }

    // MARK: The ground

    /// The height of the ground in metres at a place, before it is cut into
    /// cubes. The road and its verges, within 4.5 m of the centre line, are at 0.
    ///
    /// - Parameters:
    ///   - x: Metres to the right of the centre line.
    ///   - along: Metres along the loop, or the distance ridden: the land repeats.
    public func height(x: Float, along: Double) -> Float {
        Float(ground(Double(x), along))
    }

    /// The top of the ground's highest cube at a place, which is where a rider
    /// or anything else put on the land stands. It is 0 on the road. A wall, a
    /// tree or a tuft of grass is not counted. The land ends 84 m to either
    /// side, and beyond it this is the ground there would have been.
    public func surface(x: Float, along: Double) -> Float {
        let strip = WorldStrip(x: x)
        let h = strip.cube
        // The cube the place is in, and the ground at that cube's middle.
        let column = ((Double(x) - strip.x0) / h).rounded(.down)
        let row = (along / h).rounded(.down)
        let height = ground(strip.x0 + (column + 0.5) * h, (row + 0.5) * h)
        let top = max(0, min(Double(strip.ny - 1), roundHalfUp((height - strip.y0) / h) - 1))
        return Float(strip.y0 + (top + 1) * h)
    }

    func ground(_ x: Double, _ along: Double) -> Double {
        let out = abs(x)
        if out < 4.5 { return 0 }
        let wide = worldNoise(x, along, cell: 24, seed: 3)
        let mid = worldNoise(x, along, cell: 12, seed: 5)
        let fine = worldNoise(x, along, cell: 6, seed: 9)
        if x < 0 {
            return worldEase(6, alpine ? 24 : 46, out) * rise * (0.55 + wide * 1.1)
                + worldEase(5, 12, out) * (mid * 1.8 + fine * 0.6)
                + worldEase(40, 80, out) * rise * 1.1 * wide
        }
        return -worldEase(6, 30, out) * drop * (0.75 + wide * 0.7)
            + worldEase(5, 14, out) * (mid * 1.6 - 0.4)
            + worldEase(52, 80, out) * 4 * (wide - 0.45) * (alpine ? 2 : 1)
    }

    /// What a cube of the ground is made of.
    ///
    /// - Parameters:
    ///   - y: The height of the cube's middle.
    ///   - top: Whether it is the highest cube of its column.
    ///   - chance: The cube's own number from 0 up to 1.
    private func material(_ x: Double, _ along: Double, _ y: Double, top: Bool, chance: Double) -> UInt8 {
        let out = abs(x)
        if out < 3.5 && top {
            let dash = out < 0.26 && along.truncatingRemainder(dividingBy: 8) < 3
            let edge = out > 2.9 && out < 3.45
            return dash || edge ? WorldMaterial.line.rawValue : WorldMaterial.road.rawValue + UInt8(chance * 3)
        }
        if !top { return y < -1 && chance > 0.5 ? WorldMaterial.rock.rawValue : WorldMaterial.dirt.rawValue }
        if y < World.shore + 0.9 { return WorldMaterial.sand.rawValue }
        let patch = worldNoise(x, along, cell: 12, seed: 33)
        if alpine {
            if y > 15 + patch * 10 { return WorldMaterial.snow.rawValue }
            if x < -7 && patch > 0.5 { return WorldMaterial.rock.rawValue + (chance > 0.5 ? 1 : 0) }
        }
        return WorldMaterial.grass.rawValue + UInt8(min(2, wholePart(patch * 2.2 + chance * 0.9)))
    }

    // MARK: What stands on the land

    private func thing(_ kind: WorldThing.Kind, _ x: Double, _ along: Double, _ size: Double) -> WorldThing {
        let wrapped = (along.truncatingRemainder(dividingBy: World.loop) + World.loop).truncatingRemainder(dividingBy: World.loop)
        let foot = ground(x, along)
        switch kind {
        case .pine:
            return WorldThing(kind: kind, x: x, along: wrapped, reach: size * 0.27 + 0.5, height: size, size: size, y: foot)
        case .leafTree:
            return WorldThing(kind: kind, x: x, along: wrapped, reach: size * 0.36 + 0.5, height: size, size: size, y: foot)
        case .rock:
            // A rock is sunk a little into the ground.
            return WorldThing(kind: kind, x: x, along: wrapped, reach: size + 0.5, height: size * 1.3, size: size, y: foot + -0.3)
        case .house:
            return WorldThing(kind: kind, x: x, along: wrapped, reach: 5.2, height: 9, size: 0, y: foot + -0.5)
        }
    }

    /// The trees and rocks strewn over the land, the row of trees along the
    /// left verge, and the houses. The order matters: a later one is stamped
    /// over an earlier one.
    private func scatter() -> [WorldThing] {
        var things: [WorldThing] = []
        for n in Int32(0)..<520 {
            let far = voxelHash(n, 1)
            let along = voxelHash(n, 2) * World.loop
            let sort = voxelHash(n, 3)
            // Three in four are on the left, and most are near the road.
            let x = voxelHash(n, 4) < 0.74 ? -(8.5 + far * far * 68) : 9 + far * far * 64
            // None stand in the water, and the noise keeps some clearings open.
            if ground(x, along) < World.shore + 0.8 { continue }
            if worldNoise(x, along, cell: 48, seed: 21) < 0.34 && sort < 0.8 { continue }
            if alpine && far > 0.5 && sort > 0.5 {
                things.append(thing(.rock, x, along, 1 + sort * 1.6))
            } else if sort < (alpine ? 0.7 : 0.55) {
                things.append(thing(.pine, x, along, 6 + voxelHash(n, 5) * 7))
            } else if sort < 0.9 {
                things.append(thing(.leafTree, x, along, 5 + voxelHash(n, 5) * 3.5))
            } else {
                things.append(thing(.rock, x, along, 0.8 + voxelHash(n, 6) * 1.3))
            }
        }
        for along in stride(from: Int32(0), to: 384, by: 14) where voxelHash(along, 77) < 0.62 {
            let kind: WorldThing.Kind = voxelHash(along, 78) < 0.5 ? .pine : .leafTree
            let x = -(8 + voxelHash(along, 79) * 3)
            things.append(thing(kind, x, Double(along) + voxelHash(along, 80) * 8, 6.5 + voxelHash(along, 81) * 4))
        }
        if !alpine {
            for (x, along) in [(-19.0, 150.0), (-27, 168), (-20, 186), (22, 300)] {
                things.append(thing(.house, x, along, 0))
            }
        }
        return things
    }

    // MARK: The land as cubes

    /// The cubes of one strip of one chunk.
    ///
    /// - Parameters:
    ///   - chunk: Which 48 m of the loop, from 0. Chunk 8 is chunk 0 again.
    public func grid(chunk: Int, strip: WorldStrip) -> VoxelGrid {
        let chunk = World.wrapped(chunk)
        let x0 = strip.x0, x1 = strip.x1, y0 = strip.y0, h = strip.cube
        let nx = strip.nx, ny = strip.ny, nz = strip.nz
        var grid = VoxelGrid(nx: nx, ny: ny, nz: nz)
        let layer = nx * ny
        let count = grid.cells.count
        let start = Double(chunk) * World.span
        let columnSeed = wholePart(x0 * 7)
        let tuftSeed = wholePart(x0)
        let grass = WorldMaterial.grass.rawValue
        let flower = WorldMaterial.flower.rawValue

        for z in 0..<nz {
            let along = (start + World.span - (Double(z) - 0.5) * h + World.loop).truncatingRemainder(dividingBy: World.loop)
            for x in 1..<(nx - 1) {
                let px = x0 + (Double(x) - 0.5) * h
                let height = ground(px, along)
                let top = max(0, min(ny - 1, Int(roundHalfUp((height - y0) / h)) - 1))
                let column = x + z * layer
                // A column is filled fifteen cubes deep, which is all that can be seen of it.
                for y in max(0, top - 14)...top {
                    let chance = voxelHash(Int32(x) &+ columnSeed, Int32(y), Int32(z + chunk * 211))
                    grid.cells[column + y * nx] = material(px, along, y0 + (Double(y) + 0.5) * h, top: y == top, chance: chance)
                }
                // A flower or a tuft of grass, one cube standing on the ground.
                let chance = voxelHash(Int32(x * 3) &+ tuftSeed, Int32(z), Int32(chunk + 5))
                if abs(px) > 5 && height > World.shore + 1 && top + 1 < ny {
                    if chance < 0.035 && h < 1 {
                        grid.cells[column + (top + 1) * nx] = flower + UInt8(chance * 85)
                    } else if chance < 0.15 {
                        grid.cells[column + (top + 1) * nx] = grass + UInt8((chance * 700).truncatingRemainder(dividingBy: 3))
                    }
                }
                // The fence on the right: a rail, and a taller post every 5 m.
                if h < 1 && px > 5.5 && px < 6 + h && top + 2 < ny {
                    let post = along.truncatingRemainder(dividingBy: 5) < 0.5
                    for up in 1...(post ? 3 : 2) where post || up == 2 {
                        let index = column + (top + up) * nx
                        if index < count { grid.cells[index] = WorldMaterial.post.rawValue }
                    }
                }
                // The wall on the left, two cubes high and in places one.
                if h < 1 && px < -5.5 && px > -6.5 && top + 2 < ny {
                    let low = voxelHash(Int32(z >> 1), Int32(chunk)) < 0.25
                    for up in 1...(low ? 1 : 2) {
                        grid.cells[column + (top + up) * nx] = WorldMaterial.wall.rawValue
                    }
                }
            }
        }

        for thing in things {
            if thing.x + thing.reach < x0 || thing.x - thing.reach > x1 { continue }
            var ahead = thing.along - start
            if ahead > World.loop / 2 + World.span { ahead -= World.loop }
            if ahead < -World.loop / 2 { ahead += World.loop }
            if ahead < -thing.reach - 1 || ahead > World.span + thing.reach + 1 { continue }
            // Where it stands, in cells.
            let cz = (World.span - ahead) / h + 0.5
            let cx = (thing.x - x0) / h + 0.5
            let reach = Int((thing.reach / h).rounded(.up))
            let foot = Int(roundHalfUp((thing.y - y0) / h))
            let rows = thing.height / h
            let middleZ = Int(roundHalfUp(cz))
            let middleX = Int(roundHalfUp(cx))
            let seed = Int(wholePart(thing.along))
            let firstZ = max(0, middleZ - reach), lastZ = min(nz - 1, middleZ + reach)
            let firstX = max(1, middleX - reach), lastX = min(nx - 2, middleX + reach)
            guard firstZ <= lastZ, firstX <= lastX else { continue }
            for z in firstZ...lastZ {
                let dz = (Double(z) - cz) * h
                let hashZ = Int32(truncatingIfNeeded: Int(roundHalfUp(Double(z) - cz)) + seed)
                for x in firstX...lastX {
                    let dx = (Double(x) - cx) * h
                    let hashX = wholePart(roundHalfUp(Double(x) - 0.5 + x0 / h))
                    var up = max(0, -foot)
                    while Double(up) < rows && foot + up < ny {
                        let chance = voxelHash(hashX, Int32(up), hashZ)
                        let cell = thing.cell(dx, (Double(up) + 0.5) * h, dz, chance: chance, alpine: alpine)
                        if cell != 0 { grid.cells[x + (foot + up) * nx + z * layer] = cell }
                        up += 1
                    }
                }
            }
        }
        return grid
    }

    /// The cubes of a chunk, a grid for each of its strips: centre, left, right.
    public func grids(chunk: Int) -> [VoxelGrid] {
        WorldStrip.allCases.map { grid(chunk: chunk, strip: $0) }
    }

    /// The mesh of a strip's grid, in metres, with the chunk's start at z = 0
    /// and its end at z = -48. `chunkZ` says where to put it.
    public func mesh(_ grid: VoxelGrid, chunk: Int, strip: WorldStrip) -> VoxelMesh {
        voxelMesh(
            grid, size: strip.cubeSize, origin: strip.origin, palette: look.palette,
            jitter: WorldLook.landJitter, seed: World.wrapped(chunk) + 1)
    }

    /// The mesh of one strip of one chunk.
    public func mesh(chunk: Int, strip: WorldStrip) -> VoxelMesh {
        mesh(grid(chunk: chunk, strip: strip), chunk: chunk, strip: strip)
    }

    /// The meshes of a chunk, one for each of its strips: centre, left, right.
    public func meshes(chunk: Int) -> [VoxelMesh] {
        WorldStrip.allCases.map { mesh(chunk: chunk, strip: $0) }
    }

    private static func wrapped(_ chunk: Int) -> Int {
        ((chunk % chunkCount) + chunkCount) % chunkCount
    }

    /// Where along z a chunk's meshes go when the rider has ridden `distance`
    /// metres. A chunk is behind the rider for a while and then comes round to
    /// the far end of the road.
    public static func chunkZ(_ chunk: Int, distance: Double) -> Float {
        Float(-chunkAhead(chunk, distance: distance))
    }

    /// Whether a chunk casts a shadow when the rider has ridden `distance`
    /// metres. Only the chunks near the rider do.
    public static func chunkCastsShadow(_ chunk: Int, distance: Double) -> Bool {
        chunkAhead(chunk, distance: distance) < Double(shadowReach)
    }

    /// How far ahead of the rider a chunk starts, from 62 m behind to 322 m
    /// ahead, in the engine's 64 bits.
    private static func chunkAhead(_ chunk: Int, distance: Double) -> Double {
        var ahead = Double(wrapped(chunk)) * span - distance.truncatingRemainder(dividingBy: loop)
        while ahead < -span - 14 { ahead += loop }
        while ahead > loop - span - 14 { ahead -= loop }
        return ahead
    }

    // MARK: The mountains

    /// The mountains are cubes of 9 m, and stand still while the land moves.
    public static let mountainCubeSize: Float = 9
    public static let mountainOrigin = SIMD3<Float>(-558, -16, -567)

    /// The mountains as cubes: 1 and 2 are rock, 3 is snow, 4 and 5 are the forest at their foot.
    public func mountainGrid() -> VoxelGrid {
        var grid = VoxelGrid(nx: 124, ny: 26, nz: 64)
        for c in 0..<64 {
            for u in 1..<123 {
                let x = Double((u - 62) * 9)
                let forward = Double(c * 9)
                // They stand beyond 95 m to either side and beyond 330 m ahead.
                let out = max(abs(x) - 95, (forward - 330) * 0.9)
                let grown = worldEase(0, 260, out)
                if out < 0 { continue }
                let rolling = worldNoise(x + 900, forward, cell: 96, seed: 41) * 0.62
                    + worldNoise(x + 900, forward, cell: 48, seed: 43) * 0.28
                    + worldNoise(x, forward, cell: 24, seed: 47) * 0.14
                let ridge = pow(1 - abs(worldNoise(x + 900, forward, cell: 96, seed: 61) * 2 - 1), 1.6)
                let height = roundHalfUp(grown * (1.5 + ridge * 15 + rolling * 5) + worldEase(0, 20, out) * 1.2)
                let top = Int(min(height, 26))
                guard top > 0 else { continue }
                for y in 0..<top {
                    let up = Double(y) / 17
                    let chance = voxelHash(Int32(u), Int32(y), Int32(c))
                    let ragged = chance * 0.14
                    if up + ragged > look.snowLine + 0.12 {
                        grid[u, y, 63 - c] = 3
                    } else if up + ragged < 0.2 {
                        grid[u, y, 63 - c] = 4 + UInt8(voxelHash(Int32(u), Int32(c)) * 2)
                    } else {
                        grid[u, y, 63 - c] = 1 + UInt8(chance * 2)
                    }
                }
            }
        }
        return grid
    }

    /// The mountains' mesh, in metres. It is not bent with the road, not fogged
    /// and not moved: its colours are already mixed towards the fog.
    public func mountains() -> VoxelMesh {
        voxelMesh(
            mountainGrid(), size: World.mountainCubeSize, origin: World.mountainOrigin,
            linear: look.mountainPalette, jitter: WorldLook.mountainJitter)
    }

    // MARK: The clouds

    /// The clouds are cubes of 5 m, high up and far ahead, the same in every world.
    public static let cloudCubeSize: Float = 5
    public static let cloudOrigin = SIMD3<Float>(-375, 150, -640)

    /// Fifteen clouds, each three flat-bottomed lumps. Every cube is 1.
    public static func cloudGrid() -> VoxelGrid {
        var grid = VoxelGrid(nx: 150, ny: 9, nz: 34)
        for cloud in Int32(0)..<15 {
            let cx = 10 + voxelHash(cloud, 1) * 130
            let cz = 5 + voxelHash(cloud, 2) * 24
            let size = 5 + voxelHash(cloud, 3) * 9
            // No cube further than this from the cloud's middle can be in it.
            let far = size * 0.4 + 1
            let wide = size * 0.6 + far * 1.5
            for c in 1..<33 where abs(Double(c) - cz) <= far {
                for u in 1..<149 where abs(Double(u) - cx) <= wide {
                    for p in 2..<8 {
                        let ragged = (voxelHash(Int32(u), Int32(p), Int32(c)) - 0.5) * 0.5
                        let y = Double(p - 2) * 1.25
                        let z = Double(c) - cz
                        let x = Double(u) - cx
                        if hypotenuse((x - 0) / 1.5, y, z) < size * 0.4 + ragged
                            || hypotenuse((x - size * 0.6) / 1.5, y, z) < size * 0.26 + ragged
                            || hypotenuse((x - -size * 0.55) / 1.5, y, z) < size * 0.22 + ragged {
                            grid[u, p, c] = 1
                        }
                    }
                }
            }
        }
        return grid
    }

    /// The clouds' mesh, in metres. They are white, with their undersides drawn,
    /// and glow in the colour of the horizon. See `WorldLook.cloudGlow`. Like
    /// the mountains they are not bent with the road and not fogged, and only
    /// `cloudDrift` moves them.
    public static func clouds() -> VoxelMesh {
        voxelMesh(
            cloudGrid(), size: cloudCubeSize, origin: cloudOrigin, palette: [VoxelColor(0), WorldLook.cloud],
            jitter: WorldLook.cloudJitter, bottom: true)
    }

    /// How far the clouds have drifted sideways after `time` seconds: 20 m either way, very slowly.
    public static func cloudDrift(time: Double) -> Float {
        Float(sin(time * 0.01) * 20)
    }
}
