import Foundation
import Testing
@testable import RatasKit

// The world is checked against the canvas engine. fixtures/world.json holds
// what the engine's own generator gives when it is run under Node: the cells
// of every strip of every chunk, the mountains, the clouds and the arch, as
// counts and hashes, and the numbers that go with them. A mismatch here means
// the Swift world is not the canvas's world.

// MARK: - The fixture

private struct WorldFixture: Decodable {
    struct Strip: Decodable {
        var x0: Double
        var x1: Double
        var cube: Double
        var y0: Double
        var y1: Double
        var origin: [Float]
    }

    /// A grid and the mesh the engine made of it.
    struct Built: Decodable {
        var size: [Int]
        var cells: UInt32
        var counts: [Int]
        var faces: Int
        var mesh: UInt32
        var colour: [Double]
        var corners: [[Double]]?
    }

    /// How the engine asked its mesher for a mesh.
    struct Asked: Decodable {
        var cube: Float
        var origin: [Float]
        var jitter: Float
        var bottom: Bool
    }

    /// A world's row of the engine's table of themes.
    struct Look: Decodable {
        struct SkyLight: Decodable {
            var sky: String
            var ground: String
            var strength: Float

            init(from decoder: Decoder) throws {
                var parts = try decoder.unkeyedContainer()
                sky = try parts.decode(String.self)
                ground = try parts.decode(String.self)
                strength = try parts.decode(Float.self)
            }
        }

        var sky: [String]
        var fog: String
        var fogD: Float
        var sun: String
        var sunI: Float
        var sunDir: [Float]
        var hemi: SkyLight
        var expo: Float
        var sunDisc: [Float]?
        var grass: [String]
        var dirt: String
        var rock: [String]
        var sand: String
        var pine: [String]
        var leaf: [String]
        var trunk: String
        var flower: [String]
        var water: String
        var snow: Double
        var mtn: [String]
        var mix: Float
        var drop: Double
        var rise: Double
        var road: [String]
    }

    struct Water: Decodable {
        var colour: String
        var roughness: Float
        var metalness: Float
        var centre: [Float]
        var wide: Float
        var long: Float
        var columns: Int
        var rows: Int
    }

    /// A place on the land and the top of the ground's highest cube there, by
    /// the top cell the engine itself works out for the column the place is in.
    struct Top: Decodable {
        var strip: Int
        var x: Float
        var along: Double
        var height: Float

        init(from decoder: Decoder) throws {
            var parts = try decoder.unkeyedContainer()
            strip = try parts.decode(Int.self)
            x = try parts.decode(Float.self)
            along = try parts.decode(Double.self)
            height = try parts.decode(Float.self)
        }
    }

    struct Theme: Decodable {
        var look: Look
        var palette: [String]
        var things: [String: Int]
        var thingSums: [Double]
        var heights: [[Double]]
        var chunks: [[Built]]
        var tops: [Top]
        var mountains: Built
        var mountainPalette: [[Float]]
        var water: Water
    }

    struct Clouds: Decodable {
        var built: Built
        var asked: Asked
        var palette: [String]
        var drift: [[Double]]
        var glow: Float

        enum Keys: String, CodingKey {
            case palette, drift, glow
        }

        init(from decoder: Decoder) throws {
            built = try Built(from: decoder)
            asked = try Asked(from: decoder)
            let keyed = try decoder.container(keyedBy: Keys.self)
            palette = try keyed.decode([String].self, forKey: .palette)
            drift = try keyed.decode([[Double]].self, forKey: .drift)
            glow = try keyed.decode(Float.self, forKey: .glow)
        }
    }

    struct Arch: Decodable {
        /// How far the rider will have ridden at the arch, how far the rider has
        /// ridden, where the arch then is, and whether it is drawn.
        struct Place: Decodable {
            var at: Double?
            var distance: Double
            var z: Float
            var seen: Bool

            init(from decoder: Decoder) throws {
                var parts = try decoder.unkeyedContainer()
                at = try parts.decodeNil() ? nil : parts.decode(Double.self)
                distance = try parts.decode(Double.self)
                z = try parts.decode(Float.self)
                seen = try parts.decode(Bool.self)
            }
        }

        var built: Built
        var asked: Asked
        var palette: [[Float]]
        var rows: [String]
        var places: [Place]

        enum Keys: String, CodingKey {
            case palette, rows, places
        }

        init(from decoder: Decoder) throws {
            built = try Built(from: decoder)
            asked = try Asked(from: decoder)
            let keyed = try decoder.container(keyedBy: Keys.self)
            palette = try keyed.decode([[Float]].self, forKey: .palette)
            rows = try keyed.decode([String].self, forKey: .rows)
            places = try keyed.decode([Place].self, forKey: .places)
        }
    }

    struct Kerbs: Decodable {
        struct One: Decodable {
            var index: Int
            var centre: [Float]
            var zone: Bool
        }

        var count: Int
        var size: [Float]
        var roughness: Float
        var zoneCount: Int
        var sums: [Double]
        var some: [One]
        var offsets: [[Double]]
    }

    struct Zone: Decodable {
        var below: Float
        var base: Float
        var glow: Float
    }

    /// A chunk, how far the rider has ridden, where the chunk then is, and whether it casts a shadow.
    struct ChunkPlace: Decodable {
        var chunk: Int
        var distance: Double
        var z: Float
        var shadow: Bool

        init(from decoder: Decoder) throws {
            var parts = try decoder.unkeyedContainer()
            chunk = try parts.decode(Int.self)
            distance = try parts.decode(Double.self)
            z = try parts.decode(Float.self)
            shadow = try parts.decode(Bool.self)
        }
    }

    struct Bend: Decodable {
        var point: [Float]
        var curve: Float
        var hill: Float
        var bent: [Double]
    }

    struct Fill: Decodable {
        var strength: Float
        var from: [Float]
    }

    struct Surface: Decodable {
        struct Bevel: Decodable {
            var land: Float
            var mountains: Float
            var clouds: Float
        }

        var roughness: Float
        var bevel: Bevel
    }

    var slots: [String: UInt8]
    var loop: Double
    var chunkLength: Double
    var chunkCount: Int
    var hash: [[Double]]
    var themes: [String: Theme]
    var strips: [Strip]
    var heightXs: [Double]
    var heightAlongs: [Double]
    var mountains: Asked
    var shore: Double
    var clouds: Clouds
    var arch: Arch
    var kerbs: Kerbs
    var zone: Zone
    var chunkZ: [ChunkPlace]
    var bend: [Bend]
    var winding: [[Double]]
    var start: Double
    var fill: Fill
    var surface: Surface
    var hypot: [[Double]]
    var ease: [[Double]]
    var noise: [[Double]]
    var round: [[Double]]
}

private struct MissingTheme: Error {}

// Read from the repository, as the other fixtures are.
private func loadFixture(file: String = #filePath) throws -> WorldFixture {
    let root = URL(fileURLWithPath: file).appending(path: "../../../../..").standardized
    return try JSONDecoder().decode(WorldFixture.self, from: Data(contentsOf: root.appending(path: "fixtures/world.json")))
}

private let loaded = Result { try loadFixture() }

private func themeFixture(_ theme: WorldTheme) throws -> WorldFixture.Theme {
    guard let found = try loaded.get().themes[theme.rawValue] else { throw MissingTheme() }
    return found
}

/// Every strip of every chunk of every world, built once for all the tests that read them.
private let lands: [WorldTheme: [[VoxelGrid]]] = Dictionary(
    uniqueKeysWithValues: WorldTheme.allCases.map { theme in
        let world = World(theme: theme)
        return (theme, (0..<World.chunkCount).map { world.grids(chunk: $0) })
    })

private func land(_ theme: WorldTheme, chunk: Int, strip: WorldStrip = .centre) -> VoxelGrid {
    lands[theme]?[chunk][strip.rawValue] ?? VoxelGrid(nx: 0, ny: 0, nz: 0)
}

// MARK: - Comparing with the engine

/// The hash the fixture uses: FNV-1a, 32 bits.
private struct Fnv {
    var value: UInt32 = 0x811C_9DC5

    mutating func add(_ byte: UInt8) {
        value = (value ^ UInt32(byte)) &* 0x0100_0193
    }

    mutating func add(_ word: UInt32) {
        add(UInt8(truncatingIfNeeded: word))
        add(UInt8(truncatingIfNeeded: word >> 8))
        add(UInt8(truncatingIfNeeded: word >> 16))
        add(UInt8(truncatingIfNeeded: word >> 24))
    }
}

private func cellHash(_ grid: VoxelGrid) -> UInt32 {
    var hash = Fnv()
    for cell in grid.cells { hash.add(cell) }
    return hash.value
}

/// Over the positions, the normals and the indices, as the engine holds them.
private func meshHash(_ mesh: VoxelMesh) -> UInt32 {
    var hash = Fnv()
    for position in mesh.positions {
        hash.add(position.x.bitPattern)
        hash.add(position.y.bitPattern)
        hash.add(position.z.bitPattern)
    }
    for normal in mesh.normals {
        hash.add(UInt8(bitPattern: Int8(normal.x * 127)))
        hash.add(UInt8(bitPattern: Int8(normal.y * 127)))
        hash.add(UInt8(bitPattern: Int8(normal.z * 127)))
        hash.add(UInt8(0))
    }
    for index in mesh.indices { hash.add(index) }
    return hash.value
}

/// How many cells there are of each palette slot, from slot 1.
private func slotCounts(_ grid: VoxelGrid, slots: Int) -> [Int] {
    var counts = [Int](repeating: 0, count: slots + 1)
    for cell in grid.cells { counts[min(Int(cell), slots)] += cell > slots ? 1_000_000 : 1 }
    return Array(counts.dropFirst())
}

private func hex(_ text: String) -> VoxelColor {
    VoxelColor(UInt32(text.drop { $0 == "#" }, radix: 16) ?? 0xFF00FF)
}

private func vector(_ parts: [Float]) -> SIMD3<Float> {
    parts.count == 3 ? SIMD3(parts[0], parts[1], parts[2]) : SIMD3(.nan, .nan, .nan)
}

private func near(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ tolerance: Float) -> Bool {
    abs(a.x - b.x) <= tolerance && abs(a.y - b.y) <= tolerance && abs(a.z - b.z) <= tolerance
}

/// A grid and its mesh are the engine's: the same cells and the same squares.
/// The colours are worked in 32 bits here and in 64 there, so they are only
/// close.
private func expectBuilt(
    _ grid: VoxelGrid, _ mesh: VoxelMesh, is expected: WorldFixture.Built, _ what: String,
    at location: SourceLocation = #_sourceLocation
) {
    let note = Comment(rawValue: what)
    #expect([grid.nx, grid.ny, grid.nz] == expected.size, note, sourceLocation: location)
    #expect(slotCounts(grid, slots: expected.counts.count) == expected.counts, note, sourceLocation: location)
    #expect(cellHash(grid) == expected.cells, note, sourceLocation: location)
    #expect(mesh.faces == expected.faces, note, sourceLocation: location)
    #expect(mesh.positions.count == expected.faces * 4, note, sourceLocation: location)
    #expect(meshHash(mesh) == expected.mesh, note, sourceLocation: location)
    var sum = SIMD3<Double>(0, 0, 0)
    for colour in mesh.colors { sum += SIMD3<Double>(colour) }
    for channel in 0..<3 {
        #expect(abs(sum[channel] - expected.colour[channel]) < 0.01 + expected.colour[channel] * 1e-5, note, sourceLocation: location)
    }
    for corner in expected.corners ?? [] {
        let index = Int(corner[0])
        guard index < mesh.colors.count else {
            Issue.record("no corner \(index)", sourceLocation: location)
            continue
        }
        let colour = SIMD3(Float(corner[1]), Float(corner[2]), Float(corner[3]))
        #expect(near(mesh.colors[index], colour, 2e-6), note, sourceLocation: location)
    }
}

// MARK: - The engine's arithmetic

@Test func theArithmeticIsTheEngines() throws {
    let fixture = try loaded.get()
    for row in fixture.hash {
        #expect(voxelHash(Int32(row[0]), Int32(row[1]), Int32(row[2])) == row[3])
    }
    for row in fixture.round {
        #expect(roundHalfUp(row[0]) == row[1])
    }
    for row in fixture.hypot {
        if row.count == 3 {
            #expect(hypotenuse(row[0], row[1]) == row[2])
        } else {
            #expect(hypotenuse(row[0], row[1], row[2]) == row[3])
        }
    }
    for row in fixture.ease {
        #expect(worldEase(row[0], row[1], row[2]) == row[3])
    }
    for row in fixture.noise {
        #expect(worldNoise(row[0], row[1], cell: row[2], seed: Int32(row[3])) == row[4])
    }
}

@Test func theNoiseMeetsItselfWhereTheLoopEnds() {
    for x in stride(from: -80.0, through: 80, by: 13.5) {
        #expect(worldNoise(x, 0, cell: 24, seed: 3) == worldNoise(x, 384, cell: 24, seed: 3))
        #expect(worldNoise(x, -10.25, cell: 12, seed: 5) == worldNoise(x, 373.75, cell: 12, seed: 5))
        #expect(abs(worldNoise(x, 383.999, cell: 6, seed: 9) - worldNoise(x, 0, cell: 6, seed: 9)) < 0.001)
    }
}

// MARK: - The looks

@Test(arguments: WorldTheme.allCases)
func theLookIsTheEnginesTable(theme: WorldTheme) throws {
    let expected = try themeFixture(theme).look
    let look = WorldLook.of(theme)
    #expect(look.sky == expected.sky.map(hex))
    #expect(look.fog == hex(expected.fog))
    #expect(look.fogDensity == expected.fogD)
    #expect(look.sun == hex(expected.sun))
    #expect(look.sunStrength == expected.sunI)
    #expect(look.sunDirection == vector(expected.sunDir))
    #expect(look.skyLight == hex(expected.hemi.sky))
    #expect(look.groundLight == hex(expected.hemi.ground))
    #expect(look.skyLightStrength == expected.hemi.strength)
    #expect(look.exposure == expected.expo)
    #expect(look.sunDisc == expected.sunDisc.map(vector))
    #expect(look.grass == expected.grass.map(hex))
    #expect(look.dirt == hex(expected.dirt))
    #expect(look.rock == expected.rock.map(hex))
    #expect(look.sand == hex(expected.sand))
    #expect(look.road == expected.road.map(hex))
    #expect(look.pine == expected.pine.map(hex))
    #expect(look.leaf == expected.leaf.map(hex))
    #expect(look.trunk == hex(expected.trunk))
    #expect(look.flower == expected.flower.map(hex))
    #expect(look.water == hex(expected.water))
    #expect(look.mountain == expected.mtn.map(hex))
    #expect(look.mountainMix == expected.mix)
    #expect(look.snowLine == expected.snow)
    #expect(look.rise == expected.rise)
    #expect(look.drop == expected.drop)
}

@Test(arguments: WorldTheme.allCases)
func thePaletteIsFilledInTheEnginesOrder(theme: WorldTheme) throws {
    let expected = try themeFixture(theme).palette
    let palette = WorldLook.of(theme).palette
    #expect(palette.count == expected.count + 1)
    #expect(Array(palette.dropFirst()) == expected.map(hex))
}

@Test func theMaterialsAreTheEnginesSlots() throws {
    let slots = try loaded.get().slots
    #expect(slots.count == WorldMaterial.allCases.count)
    for material in WorldMaterial.allCases {
        let name = material == .window ? "win" : "\(material)"
        #expect(slots[name] == material.rawValue, "\(name)")
    }
    // Every place in the palette belongs to one material.
    for slot in UInt8(1)...28 {
        #expect(WorldMaterial.allCases.filter { $0.slots.contains(slot) }.count == 1)
        #expect(WorldMaterial(slot: slot)?.slots.contains(slot) == true)
    }
    #expect(WorldMaterial(slot: 0) == nil)
    #expect(WorldMaterial(slot: 29) == nil)
    #expect(WorldMaterial(slot: 10) == .road)
}

@Test func theLightsAndSurfacesAreTheEngines() throws {
    let fixture = try loaded.get()
    #expect(WorldLook.fillStrength == fixture.fill.strength)
    #expect(WorldLook.fillDirection == vector(fixture.fill.from))
    #expect(WorldLook.roughness == fixture.surface.roughness)
    #expect(WorldLook.landBevel == fixture.surface.bevel.land)
    #expect(WorldLook.mountainBevel == fixture.surface.bevel.mountains)
    #expect(WorldLook.cloudBevel == fixture.surface.bevel.clouds)
    #expect(WorldLook.cloudGlow == fixture.clouds.glow)
    #expect(WorldKerbs.roughness == fixture.kerbs.roughness)
}

// MARK: - The ground

@Test(arguments: WorldTheme.allCases)
func theGroundIsAsHighAsTheEngines(theme: WorldTheme) throws {
    let fixture = try loaded.get()
    let expected = try themeFixture(theme).heights
    let world = World(theme: theme)
    #expect(expected.count == fixture.heightXs.count)
    for (x, row) in zip(fixture.heightXs, expected) {
        for (along, height) in zip(fixture.heightAlongs, row) {
            #expect(world.ground(x, along) == height, "x \(x), along \(along)")
            #expect(world.height(x: Float(x), along: along) == Float(height))
            // The land repeats, so a distance ridden will do for a place along it.
            #expect(world.height(x: Float(x), along: along + 384 * 150) == Float(height))
        }
    }
}

@Test(arguments: WorldTheme.allCases)
func theGroundIsFlatToFourAndAHalfMetresFromTheCentreLine(theme: WorldTheme) {
    let world = World(theme: theme)
    for along in stride(from: 0.0, to: 384, by: 7.25) {
        for x in stride(from: Float(-4.49), through: 4.49, by: 0.449) {
            #expect(world.height(x: x, along: along) == 0)
            #expect(world.surface(x: x, along: along) == 0)
        }
        // The land rises on the left and falls on the right.
        #expect(world.height(x: -46, along: along) > 2)
        #expect(world.height(x: 40, along: along) < -2)
    }
}

@Test func theSurfaceIsTheTopOfTheGroundsHighestCube() {
    let world = World(theme: .lake)
    for strip in WorldStrip.allCases {
        let grid = world.grid(chunk: 2, strip: strip)
        let cube = strip.cubeSize
        for column in stride(from: 1, to: strip.nx - 1, by: 3) {
            for row in stride(from: 1, to: strip.nz - 1, by: 5) {
                // The middle of the cell, across and along the loop.
                let x = strip.origin.x + (Float(column) + 0.5) * cube
                let along = Double(96 - (strip.origin.z + (Float(row) + 0.5) * cube))
                let surface = world.surface(x: x, along: along)
                #expect(abs(surface - world.height(x: x, along: along)) <= cube / 2)
                // There is a cube under the surface, and it is a whole number of cubes up.
                let level = (surface - strip.origin.y) / cube
                #expect(level == level.rounded() && level >= 1)
                #expect(grid.at(column, Int(level) - 1, row) != 0)
                #expect(WorldStrip(x: x) == strip)
            }
        }
    }
}

@Test(arguments: WorldTheme.allCases)
func theSurfaceIsWhereTheEnginePutsTheTopOfTheGround(theme: WorldTheme) throws {
    let tops = try themeFixture(theme).tops
    let world = World(theme: theme)
    #expect(tops.count >= 24)
    for top in tops {
        // Anywhere in a column, and any number of loops on or back, the top is the column's.
        #expect(WorldStrip(x: top.x).rawValue == top.strip)
        #expect(world.surface(x: top.x, along: top.along) == top.height, "x \(top.x), along \(top.along)")
    }
    // They are not all on the flat: some are up the bank and some down by the water.
    #expect(tops.contains { $0.height >= 9 } && tops.contains { $0.height <= -7 } && tops.contains { $0.height == 0 })
}

@Test(arguments: WorldTheme.allCases)
func theSameThingsStandOnTheLand(theme: WorldTheme) throws {
    let expected = try themeFixture(theme)
    let things = World(theme: theme).things
    #expect(things.filter { $0.kind == .pine }.count == expected.things["pine"])
    #expect(things.filter { $0.kind == .leafTree }.count == expected.things["leafTree"])
    #expect(things.filter { $0.kind == .rock }.count == expected.things["rock"])
    #expect(things.filter { $0.kind == .house }.count == expected.things["house"])
    // Summed in the engine's order, so each one is where the engine's is.
    let sums = [
        things.reduce(0) { $0 + $1.x }, things.reduce(0) { $0 + $1.along }, things.reduce(0) { $0 + $1.y },
        things.reduce(0) { $0 + $1.reach }, things.reduce(0) { $0 + $1.height },
    ]
    #expect(sums == expected.thingSums)
}

// MARK: - The land as cubes

@Test func theStripsAreTheEngines() throws {
    let fixture = try loaded.get()
    #expect(Double(World.length) == fixture.loop)
    #expect(Double(World.chunkLength) == fixture.chunkLength)
    #expect(World.chunkCount == fixture.chunkCount)
    #expect(Double(World.shoreLevel) == Double(Float(fixture.shore)))
    #expect(World.shore == fixture.shore)
    #expect(World.rideStart == fixture.start)
    #expect(fixture.strips.count == WorldStrip.allCases.count)
    for (strip, expected) in zip(WorldStrip.allCases, fixture.strips) {
        #expect(strip.across == Float(expected.x0)...Float(expected.x1))
        #expect(strip.heights == Float(expected.y0)...Float(expected.y1))
        #expect(strip.cubeSize == Float(expected.cube))
        #expect(strip.origin == vector(expected.origin))
    }
}

@Test(arguments: WorldTheme.allCases)
func everyStripOfEveryChunkIsTheEnginesCubeForCube(theme: WorldTheme) throws {
    let expected = try themeFixture(theme).chunks
    let world = World(theme: theme)
    #expect(expected.count == World.chunkCount)
    for (chunk, strips) in expected.enumerated() {
        #expect(strips.count == WorldStrip.allCases.count)
        for (strip, built) in zip(WorldStrip.allCases, strips) {
            let grid = land(theme, chunk: chunk, strip: strip)
            let mesh = world.mesh(grid, chunk: chunk, strip: strip)
            expectBuilt(grid, mesh, is: built, "\(theme) chunk \(chunk) \(strip)")
        }
    }
}

@Test func theLoopComesRoundToItsFirstChunk() {
    let world = World(theme: .dusk)
    #expect(world.grid(chunk: 8, strip: .centre).cells == world.grid(chunk: 0, strip: .centre).cells)
    #expect(world.grid(chunk: -1, strip: .right).cells == world.grid(chunk: 7, strip: .right).cells)
    #expect(world.meshes(chunk: 9).map(\.faces) == world.meshes(chunk: 1).map(\.faces))
}

@Test func aChunkStandsInMetresInTheEnginesFrame() {
    let world = World(theme: .lake)
    let meshes = world.meshes(chunk: 3)
    #expect(meshes.count == 3)
    for (strip, mesh) in zip(WorldStrip.allCases, meshes) {
        let xs = mesh.positions.map(\.x), ys = mesh.positions.map(\.y), zs = mesh.positions.map(\.z)
        // Across, it fills its strip. Along, it starts at 0 and ends 48 m ahead, which is -z.
        #expect(xs.min() == strip.across.lowerBound && xs.max() == strip.across.upperBound)
        #expect(zs.min() == -48 && zs.max() == 0)
        #expect((ys.min() ?? 0) >= strip.heights.lowerBound && (ys.max() ?? 0) <= strip.heights.upperBound)
        #expect(mesh.slots.allSatisfy { $0 >= 1 && $0 <= 28 })
        // Land has no faces that look down.
        #expect(!mesh.normals.contains(SIMD3(0, -1, 0)))
    }
    // The road's top is at the height the rider rides at.
    let centre = meshes[0]
    let road = centre.positions.indices.filter { WorldMaterial(slot: centre.slots[$0]) == .road && centre.normals[$0].y == 1 }
    #expect(!road.isEmpty && road.allSatisfy { centre.positions[$0].y == 0 })
}

@Test func aChunkIsPutWhereTheEnginePutsIt() throws {
    let places = try loaded.get().chunkZ
    #expect(places.count > 20)
    for place in places {
        #expect(World.chunkZ(place.chunk, distance: place.distance) == place.z, "chunk \(place.chunk) at \(place.distance)")
        #expect(World.chunkCastsShadow(place.chunk, distance: place.distance) == place.shadow)
    }
    // A chunk whose start is 100 m ahead casts no shadow, and one a hair nearer does.
    #expect(!World.chunkCastsShadow(3, distance: 44))
    #expect(World.chunkCastsShadow(3, distance: 44.00000001))
    #expect(places.contains { $0.distance == 44.00000001 && $0.chunk == 4 })
    // At the start the first chunk is the 48 m ahead, and the last is the 48 m behind.
    #expect(World.chunkZ(0, distance: 0) == 0)
    #expect(World.chunkZ(7, distance: 0) == 48)
    // Every chunk has a place of its own, 48 m from the next, from 62 m behind to 322 m ahead.
    for distance in [0.0, 13.5, 250, 12345.75] {
        let zs = (0..<8).map { World.chunkZ($0, distance: distance) }.sorted()
        #expect(zip(zs, zs.dropFirst()).allSatisfy { $1 - $0 == 48 })
        #expect((zs.first ?? 0) >= -322 && (zs.last ?? 0) <= 62)
    }
}

// MARK: - The design, in cubes

/// The cells of the centre strip with the place of each in metres: across, and along the loop.
private func centreCells(_ theme: WorldTheme, chunk: Int, _ body: (_ x: Double, _ along: Double, _ y: Int, _ cell: UInt8) -> Void) {
    let grid = land(theme, chunk: chunk)
    for z in 1..<(grid.nz - 1) {
        for x in 1..<(grid.nx - 1) {
            let across = -16 + (Double(x) - 0.5) * 0.5
            let along = Double(chunk) * 48 + 48 - (Double(z) - 0.5) * 0.5
            for y in 0..<grid.ny where grid[x, y, z] != 0 {
                body(across, along, y, grid[x, y, z])
            }
        }
    }
}

/// The row of cubes the road is the top of, in the centre strip.
private let roadRow = 31

@Test(arguments: WorldTheme.allCases)
func theRoadIsSevenMetresWide(theme: WorldTheme) {
    for chunk in 0..<8 {
        var across: [Double: Set<Double>] = [:]
        centreCells(theme, chunk: chunk) { x, along, y, cell in
            let material = WorldMaterial(slot: cell)
            if material == .road || material == .line {
                #expect(y == roadRow)
                across[along, default: []].insert(x)
            }
        }
        // Fourteen half-metre cubes at every step along, from 3.5 m left to 3.5 m right.
        #expect(across.count == 96)
        for cubes in across.values {
            #expect(cubes.count == 14)
            #expect(cubes.min() == -3.25 && cubes.max() == 3.25)
        }
    }
}

@Test func theRoadIsThreeGreysWithAnEdgeLineOnEachSide() {
    var greys: Set<UInt8> = []
    centreCells(.lake, chunk: 1) { x, _, y, cell in
        guard y == roadRow, abs(x) < 3.5 else { return }
        if abs(x) == 3.25 {
            // The outer half metre on each side.
            #expect(cell == WorldMaterial.line.rawValue)
        } else if abs(x) > 0.26 {
            #expect(WorldMaterial(slot: cell) == .road)
            greys.insert(cell)
        }
    }
    #expect(greys == [8, 9, 10])
}

@Test func theCentreDashesAreThreeMetresOnAndFiveOff() {
    for chunk in 0..<8 {
        var painted = 0
        centreCells(.alpine, chunk: chunk) { x, along, y, cell in
            guard y == roadRow, abs(x) == 0.25 else { return }
            // A dash is 1 m wide, and starts every 8 m.
            let on = along.truncatingRemainder(dividingBy: 8) < 3
            #expect((cell == WorldMaterial.line.rawValue) == on, "along \(along)")
            if on { painted += 1 }
        }
        // Six dashes to a chunk, each two cubes wide and six long.
        #expect(painted == 6 * 2 * 6)
    }
}

@Test(arguments: WorldTheme.allCases)
func theWallIsOnTheLeftAndTheFenceOnTheRight(theme: WorldTheme) {
    for chunk in 0..<8 {
        var wall: [Double: Int] = [:]
        var fence: [Double: [Int]] = [:]
        centreCells(theme, chunk: chunk) { x, along, y, cell in
            if cell == WorldMaterial.wall.rawValue {
                // 5.5 to 6.5 m left of the centre line. No house stands in this strip.
                #expect(x == -5.75 || x == -6.25)
                if x == -5.75 { wall[along, default: 0] += 1 }
            }
            if cell == WorldMaterial.post.rawValue {
                // 5.5 to 6.5 m right of it.
                #expect(x == 5.75 || x == 6.25)
                if x == 5.75 { fence[along, default: []].append(y) }
            }
        }
        // The wall is unbroken, 1 m high and in places half a metre.
        #expect(wall.count == 96)
        #expect(wall.values.allSatisfy { $0 == 1 || $0 == 2 })
        #expect(wall.values.contains(2))
        // The fence is unbroken too: a rail, and a post of three cubes every 5 m.
        #expect(fence.count == 96)
        for (along, cubes) in fence {
            // The ground under it is at the road's height, so the rail is from 0.5 to 1 m up.
            let post = along.truncatingRemainder(dividingBy: 5) < 0.5
            #expect(cubes == (post ? [roadRow + 1, roadRow + 2, roadRow + 3] : [roadRow + 2]), "along \(along)")
        }
    }
}

@Test func theLowStretchesOfTheWallAreAboutOneMetreInFour() {
    var low = 0
    var all = 0
    for theme in WorldTheme.allCases {
        for chunk in 0..<8 {
            var wall: [Double: Int] = [:]
            centreCells(theme, chunk: chunk) { x, along, _, cell in
                if cell == WorldMaterial.wall.rawValue && x == -5.75 { wall[along, default: 0] += 1 }
            }
            all += wall.count
            low += wall.values.filter { $0 == 1 }.count
        }
    }
    #expect(Double(low) / Double(all) > 0.15 && Double(low) / Double(all) < 0.35)
}

@Test func thereAreFourHousesAndNoneInAlpine() {
    // The roof, the walls above the foot and the windows have places in the palette that nothing else uses.
    let house = WorldMaterial.roof.rawValue...WorldMaterial.window.rawValue
    #expect(house == 23...25 && WorldMaterial.house.rawValue == 24)
    for theme in WorldTheme.allCases {
        var cubes = 0
        for chunk in 0..<8 {
            for strip in WorldStrip.allCases {
                for cell in land(theme, chunk: chunk, strip: strip).cells where house.contains(cell) { cubes += 1 }
            }
        }
        let houses = World(theme: theme).things.filter { $0.kind == .house }
        if theme == .alpine {
            #expect(cubes == 0)
            #expect(houses.isEmpty)
        } else {
            #expect(cubes > 1000)
            #expect(houses.count == 4)
            #expect(houses.filter { $0.x < 0 }.count == 3)
        }
    }
}

@Test func mostTreesStandOnTheLeftAndARowOfThemAlongTheVerge() {
    for theme in WorldTheme.allCases {
        let trees = World(theme: theme).things.filter { $0.kind == .pine || $0.kind == .leafTree }
        let left = trees.filter { $0.x < 0 }.count
        #expect(Double(left) / Double(trees.count) > 0.7)
        // Pines are 6 to 13 m tall and leafy trees 5 to 8.5 m.
        #expect(trees.allSatisfy { $0.kind == .pine ? $0.size >= 6 && $0.size <= 13 : $0.size >= 5 && $0.size <= 10.5 })
        // None stands on the road, the wall or the fence.
        #expect(trees.allSatisfy { $0.x <= -8 || $0.x >= 9 })
        #expect(trees.filter { $0.x >= -11 && $0.x <= -8 }.count >= 10)
    }
}

@Test func thereIsSnowOnTheGroundOnlyInAlpine() {
    for theme in WorldTheme.allCases {
        let snow = (0..<8).reduce(0) { sum, chunk in
            sum + land(theme, chunk: chunk, strip: .left).cells.filter { $0 == WorldMaterial.snow.rawValue }.count
        }
        #expect((snow > 0) == (theme == .alpine))
    }
}

// MARK: - The mountains and the clouds

@Test(arguments: WorldTheme.allCases)
func theMountainsAreTheEngines(theme: WorldTheme) throws {
    let fixture = try loaded.get()
    let expected = try themeFixture(theme)
    let world = World(theme: theme)
    #expect(World.mountainCubeSize == fixture.mountains.cube)
    #expect(World.mountainOrigin == vector(fixture.mountains.origin))
    #expect(WorldLook.mountainJitter == fixture.mountains.jitter)
    #expect(!fixture.mountains.bottom)
    let palette = world.look.mountainPalette
    #expect(palette.count == expected.mountainPalette.count + 1)
    for (mixed, engine) in zip(palette.dropFirst(), expected.mountainPalette) {
        #expect(near(mixed, vector(engine), 2e-6))
    }
    let grid = world.mountainGrid()
    expectBuilt(grid, world.mountains(), is: expected.mountains, "\(theme) mountains")
}

@Test func aMountainHasThreeBands() {
    let grid = World(theme: .lake).mountainGrid()
    var lowest = [Int](repeating: .max, count: 6)
    var highest = [Int](repeating: .min, count: 6)
    for z in 0..<grid.nz {
        for y in 0..<grid.ny {
            for x in 0..<grid.nx where grid[x, y, z] != 0 {
                let slot = Int(grid[x, y, z])
                lowest[slot] = min(lowest[slot], y)
                highest[slot] = max(highest[slot], y)
            }
        }
    }
    // Forest at the foot, then rock, then snow.
    #expect(lowest[4] == 0 && lowest[5] == 0)
    #expect(highest[4] < lowest[3] && highest[5] < lowest[3])
    #expect(lowest[1] > 0 && lowest[1] <= highest[4] + 1)
    #expect(highest[3] > highest[1])
    // None stands within 95 m of the road before 330 m ahead.
    for z in 28..<grid.nz {
        for x in 52...72 {
            #expect(grid[x, 0, z] == 0)
        }
    }
}

@Test func theCloudsAreTheEngines() throws {
    let expected = try loaded.get().clouds
    #expect(World.cloudCubeSize == expected.asked.cube)
    #expect(World.cloudOrigin == vector(expected.asked.origin))
    #expect(WorldLook.cloudJitter == expected.asked.jitter)
    #expect(expected.asked.bottom)
    #expect([WorldLook.cloud] == expected.palette.map(hex))
    let mesh = World.clouds()
    expectBuilt(World.cloudGrid(), mesh, is: expected.built, "clouds")
    // Their undersides are drawn.
    #expect(mesh.normals.contains(SIMD3(0, -1, 0)))
    for row in expected.drift {
        #expect(abs(World.cloudDrift(time: row[0]) - Float(row[1])) < 1e-5)
    }
}

// MARK: - The arch and the kerb

@Test func theArchIsTheEngines() throws {
    let expected = try loaded.get().arch
    #expect(WorldArch.cubeSize == expected.asked.cube)
    #expect(WorldArch.origin == vector(expected.asked.origin))
    #expect(WorldLook.archJitter == expected.asked.jitter)
    #expect(expected.asked.bottom)
    #expect(WorldArch.palette.count == expected.palette.count + 1)
    for (colour, engine) in zip(WorldArch.palette.dropFirst(), expected.palette) {
        #expect(near(colour, vector(engine), 2e-6))
    }
    let grid = WorldArch.grid()
    expectBuilt(grid, WorldArch.mesh(), is: expected.built, "arch")
    // Cell for cell: the two middle slices are the same and the outer two are empty.
    #expect(expected.rows.count == grid.ny)
    for (fromTop, row) in expected.rows.enumerated() {
        let y = grid.ny - 1 - fromTop
        for z in [1, 2] {
            #expect((0..<grid.nx).map { String(grid[$0, y, z]) }.joined() == row)
        }
        #expect((0..<grid.nx).allSatisfy { grid[$0, y, 0] == 0 && grid[$0, y, 3] == 0 })
    }
}

@Test func theArchIsTwoPostsAndABeam() {
    let mesh = WorldArch.mesh()
    let xs = mesh.positions.map(\.x), ys = mesh.positions.map(\.y), zs = mesh.positions.map(\.z)
    // 11 m wide, 7 m high and 1 m deep, standing on the road across the centre line.
    #expect(xs.min() == -5.5 && xs.max() == 5.5)
    #expect(ys.min() == 0 && ys.max() == 7)
    #expect(zs.min() == -0.5 && zs.max() == 0.5)
    let grid = WorldArch.grid()
    // Under the beam, 9 m are clear between the posts, 5.5 m up.
    let clear = (0..<grid.nx).filter { grid[$0, 5, 1] == 0 && $0 >= 1 && $0 <= 22 }
    #expect(clear.count == 18)
    #expect((0..<11).allSatisfy { y in clear.allSatisfy { grid[$0, y, 1] == 0 } })
    // The beam is 1.5 m deep, with a cream stripe along its underside.
    #expect(clear.allSatisfy { grid[$0, 11, 1] == WorldArch.stripe && grid[$0, 12, 1] == WorldArch.marker && grid[$0, 13, 1] == WorldArch.marker })
    #expect(grid[1, 0, 1] == WorldArch.foot && grid[22, 0, 2] == WorldArch.foot)
}

@Test func theArchsCubesTakeTheZonesColourExceptItsStripe() throws {
    let zone = try loaded.get().zone
    #expect(worldZoneGlow == zone.glow)
    let mesh = WorldArch.mesh()
    let orange = VoxelColor(0xFF5A2E).linear
    #expect(mesh.slots.contains(WorldArch.marker) && mesh.slots.contains(WorldArch.stripe) && mesh.slots.contains(WorldArch.foot))
    for corner in mesh.colors.indices {
        // The renderer knows a zone cube by its red, whatever its shade and however dark its corner.
        let takes = WorldArch.takesZoneColor(mesh.slots[corner])
        #expect((mesh.colors[corner].x < zone.below) == takes)
        let drawn = worldZoneColor(mesh.colors[corner], zone: orange)
        #expect(drawn == (takes ? orange * (zone.base + mesh.colors[corner].y) : mesh.colors[corner]))
    }
    #expect(WorldArch.takesZoneColor(WorldArch.marker) && WorldArch.takesZoneColor(WorldArch.foot))
    #expect(!WorldArch.takesZoneColor(WorldArch.stripe))
}

@Test func theArchStandsWhereTheEnginePutsIt() throws {
    let places = try loaded.get().arch.places
    for place in places {
        guard let at = place.at else {
            // With no arch, the engine puts it far behind and nothing is beyond it.
            #expect(!WorldArch.isSeen(z: place.z))
            #expect(!WorldKerbs.showsNextZone(z: -362, arch: nil))
            #expect(WorldKerbs.showsNextZone(z: -362, arch: nil) == (-362 < place.z))
            continue
        }
        let z = WorldArch.z(at: at, distance: place.distance)
        #expect(z == place.z)
        #expect(WorldArch.isSeen(z: z) == place.seen)
    }
    #expect(places.contains { $0.seen } && places.contains { !$0.seen })
}

@Test func theKerbIsTheEngines() throws {
    let expected = try loaded.get().kerbs
    #expect(WorldKerbs.count == expected.count)
    #expect(WorldKerbs.size == vector(expected.size))
    let kerbs = (0..<WorldKerbs.count).map(WorldKerbs.kerb)
    #expect(kerbs.filter(\.zone).count == expected.zoneCount)
    for axis in 0..<3 {
        #expect(abs(kerbs.reduce(0) { $0 + Double($1.centre[axis]) } - expected.sums[axis]) < 1e-3)
    }
    for one in expected.some {
        #expect(WorldKerbs.kerb(one.index) == WorldKerb(centre: vector(one.centre), zone: one.zone))
    }
    for row in expected.offsets {
        #expect(WorldKerbs.offset(distance: row[0]) == Float(row[1]))
    }
}

@Test func theKerbBlocksLineBothEdgesOfTheRoadAMetreApart() {
    let kerbs = (0..<WorldKerbs.count).map(WorldKerbs.kerb)
    for side in [Float(-1), 1] {
        let blocks = kerbs.filter { $0.centre.x == side * 3.75 }
        #expect(blocks.count == 192)
        let zs = blocks.map(\.centre.z).sorted()
        // A block is 1 m long and the next starts 1 m after it ends.
        #expect(zip(zs, zs.dropFirst()).allSatisfy { $1 - $0 == WorldKerbs.spacing })
        #expect(WorldKerbs.spacing - WorldKerbs.size.z == 1)
        #expect(zs.first == -362 && zs.last == 20)
        // By turns off-white and the colour of the zone.
        let inOrder = blocks.sorted { $0.centre.z < $1.centre.z }
        #expect(zip(inOrder, inOrder.dropFirst()).allSatisfy { $0.zone != $1.zone })
    }
    // A block stands 32 cm above the road, and its inner face is at the road's edge.
    let block = WorldKerbs.kerb(0)
    #expect(abs(block.centre.y + WorldKerbs.size.y / 2 - 0.32) < 1e-6)
    #expect(abs(block.centre.x) - WorldKerbs.size.x / 2 == 3.5)
    // The kerb comes back to its place when a coloured block has taken the place of the last.
    #expect(WorldKerbs.offset(distance: 4) == 0)
    #expect(WorldKerbs.offset(distance: 1001) == 1)
}

@Test func theKerbBeyondTheArchIsInTheNextZonesColour() throws {
    let zone = try loaded.get().zone
    let yellow = VoxelColor(0xFFC53D).linear
    let coloured = WorldKerbs.kerb(0)
    let plain = WorldKerbs.kerb(2)
    #expect(coloured.zone && !plain.zone)
    // A coloured block is the zone's colour as it is, and a plain one is cream.
    #expect(near(WorldKerbs.color(coloured, zone: yellow), yellow * (zone.base + WorldLook.zoneMarker.y), 1e-6))
    #expect(near(WorldKerbs.color(coloured, zone: yellow), yellow, 1e-6))
    #expect(WorldKerbs.color(plain, zone: yellow) == WorldLook.cream.linear)
    #expect(WorldLook.zoneMarker.x < zone.below && WorldLook.cream.linear.x > zone.below)
    #expect(WorldKerbs.showsNextZone(z: -120, arch: -100))
    #expect(!WorldKerbs.showsNextZone(z: -80, arch: -100))
    #expect(!WorldKerbs.showsNextZone(z: -100, arch: -100))
}

// MARK: - The bend and the water

@Test func theBendIsTheShaders() throws {
    let fixture = try loaded.get()
    #expect(fixture.bend.count >= 8)
    for row in fixture.bend {
        let point = vector(row.point)
        let bent = worldBend(point, curve: row.curve, hill: row.hill)
        // The engine's lines were worked in 64 bits and this in 32, as a shader works.
        for axis in 0..<3 {
            #expect(abs(Double(bent[axis]) - row.bent[axis]) <= 1e-5 * max(1, abs(row.bent[axis])), "\(row.point)")
        }
        #expect(bent.z == point.z)
    }
    for row in fixture.winding {
        #expect(abs(Double(worldWindingCurve(Float(row[0]), distance: row[1])) - row[2]) < 1e-9)
    }
}

@Test func theBendMovesWhatIsAheadAndLeavesTheRest() {
    // A point d metres ahead goes sideways by the curve times d squared, and up by the hill times d squared over d + 30.
    #expect(worldBend(SIMD3(0, 0, -100), curve: 0.00035, hill: 0) == SIMD3(3.5, 0, -100))
    #expect(near(worldBend(SIMD3(1, 2, -30), curve: 0, hill: 0.16), SIMD3(1, 2 + 0.16 * 900 / 60, -30), 1e-6))
    // The rider's own place and everything behind stay where they are.
    #expect(worldBend(SIMD3(1, 2, 0), curve: 0.00035, hill: 0.16) == SIMD3(1, 2, 0))
    #expect(worldBend(SIMD3(-3, 0.5, 15), curve: -0.0005, hill: 0.16) == SIMD3(-3, 0.5, 15))
    // A negative curve bends to the left.
    #expect(worldBend(SIMD3(0, 0, -50), curve: -0.0003, hill: 0).x < 0)
    // Left to itself the road winds no further than 1.4 times the curve, either way.
    let winding = stride(from: 0.0, to: 2000, by: 10).map { worldWindingCurve(0.0003, distance: $0) }
    #expect((winding.max() ?? 0) <= 0.00042 && (winding.max() ?? 0) > 0.000419)
    #expect((winding.min() ?? 0) >= -0.00042 && (winding.min() ?? 0) < -0.000419)
}

@Test(arguments: WorldTheme.allCases)
func theWaterIsTheEnginesSheet(theme: WorldTheme) throws {
    let expected = try themeFixture(theme).water
    let water = World(theme: theme).water
    #expect(water.color == hex(expected.colour))
    #expect(water.level == expected.centre[1])
    #expect(World(theme: theme).waterLevel == water.level)
    let centre = vector(expected.centre)
    #expect(water.min == centre - SIMD3(expected.wide / 2, 0, expected.long / 2))
    #expect(water.max == centre + SIMD3(expected.wide / 2, 0, expected.long / 2))
    #expect(WorldWater.columns == expected.columns && WorldWater.rows == expected.rows)
    #expect(WorldWater.roughness == expected.roughness && WorldWater.metalness == expected.metalness)
    // 5.6 m below the road, and 15 m in the mountains.
    #expect(water.level == (theme == .alpine ? -15 : -5.6))
}

// MARK: - The cost

@Test func aChunkIsBuiltInGoodTime() {
    let world = World(theme: .lake)
    let clock = ContinuousClock()
    var faces = 0
    var gridTime = Duration.zero
    var meshTime = Duration.zero
    let rounds = 3
    for round in 0..<rounds {
        for strip in WorldStrip.allCases {
            var grid = VoxelGrid(nx: 1, ny: 1, nz: 1)
            gridTime += clock.measure { grid = world.grid(chunk: round, strip: strip) }
            meshTime += clock.measure { faces += world.mesh(grid, chunk: round, strip: strip).faces }
        }
    }
    let milliseconds = { (time: Duration) in Double(time.components.attoseconds) / 1e15 / Double(rounds) + Double(time.components.seconds) * 1000 / Double(rounds) }
    print("One chunk of three strips: \(milliseconds(gridTime)) ms for the cubes, \(milliseconds(meshTime)) ms for the mesh, \(faces / rounds) faces.")
    #expect(faces > 0)
    // Generous, so that a slow machine and an unoptimised build pass. It is there to catch a blunder.
    #expect(milliseconds(gridTime + meshTime) < 5000)
}
