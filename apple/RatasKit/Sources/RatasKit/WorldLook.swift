// The three worlds of the canvas as colours and numbers: the sky, the fog, the
// light, and the palette the land is built from. See "The look" in
// docs/cycling-app.md.
//
// Every value is the canvas engine's own, from its table of themes.

/// A world the rider can be in.
public enum WorldTheme: String, CaseIterable, Sendable {
    case lake, dusk, alpine
}

/// What a cube of the land is made of. The raw value is its first place in the
/// palette, and a material with shades takes the places after it.
public enum WorldMaterial: UInt8, CaseIterable, Sendable {
    case grass = 1
    case dirt = 4
    case rock = 5
    case sand = 7
    case road = 8
    /// The paint on the road: the centre dashes and the edge lines.
    case line = 11
    case pine = 12
    case leaf = 15
    case trunk = 18
    case flower = 19
    /// The stone wall on the left, and the foot of a house.
    case wall = 22
    case roof = 23
    case house = 24
    case window = 25
    /// The fence on the right.
    case post = 26
    case snow = 27
    /// The pale trunk of a leaf tree.
    case birch = 28

    /// How many places in the palette it takes, one for each shade.
    public var shades: Int {
        switch self {
        case .grass, .road, .pine, .leaf, .flower: 3
        case .rock: 2
        default: 1
        }
    }

    /// Its places in the palette.
    public var slots: ClosedRange<UInt8> {
        rawValue...(rawValue + UInt8(shades - 1))
    }

    /// The material at a place in the palette.
    public init?(slot: UInt8) {
        guard let found = WorldMaterial.allCases.first(where: { $0.slots.contains(slot) }) else { return nil }
        self = found
    }
}

/// How one world looks.
public struct WorldLook: Sendable {
    /// The sky at the top, in the middle and at the horizon.
    public var sky: [VoxelColor]
    public var fog: VoxelColor
    /// Fog hides `1 - exp(-(distance * density)²)` of a thing.
    public var fogDensity: Float
    public var sun: VoxelColor
    public var sunStrength: Float
    /// Towards the sun, as written: not of length one.
    public var sunDirection: SIMD3<Float>
    /// The light from above and from below, and its strength.
    public var skyLight: VoxelColor
    public var groundLight: VoxelColor
    public var skyLightStrength: Float
    /// What the tone mapping multiplies by.
    public var exposure: Float
    /// Where the sun is drawn in the sky. Only the dusk has one.
    public var sunDisc: SIMD3<Float>?

    public var grass: [VoxelColor]
    public var dirt: VoxelColor
    public var rock: [VoxelColor]
    /// The beach, and the dust behind a fast wheel.
    public var sand: VoxelColor
    public var road: [VoxelColor]
    public var pine: [VoxelColor]
    public var leaf: [VoxelColor]
    public var trunk: VoxelColor
    public var flower: [VoxelColor]
    public var water: VoxelColor
    /// The rock of the mountains, two shades.
    public var mountain: [VoxelColor]
    /// How far the mountains' colours are pulled towards the fog. Their snow gets 0.6 of it.
    public var mountainMix: Float
    /// How high up a mountain the snow starts: 0.12 above this share of 17
    /// cubes, with a ragged edge.
    public var snowLine: Double
    /// How far the left bank rises, in metres before the noise scales it.
    public var rise: Double
    /// How far the right side falls towards the water, in metres before the noise scales it.
    public var drop: Double

    /// The same in every world.
    public static let line = VoxelColor(0xF4F1E6)
    public static let wall = VoxelColor(0xB9B3A6)
    public static let roof = VoxelColor(0xC4523C)
    public static let house = VoxelColor(0xF3E8D2)
    public static let window = VoxelColor(0xFFD98A)
    public static let post = VoxelColor(0xF5F1E8)
    public static let snow = VoxelColor(0xF7FBFF)
    public static let birch = VoxelColor(0xE8E6DF)
    public static let mountainSnow = VoxelColor(0xF4F8FC)
    public static let cloud = VoxelColor(0xFFFFFF)
    /// The plain blocks of the kerb and the stripe on the arch.
    public static let cream = VoxelColor(0xFBF7EA)
    /// The foot of the arch.
    public static let archFoot = VoxelColor(0x1C2A38)
    /// A cube that is drawn in the zone's colour is built in this one, in linear
    /// light. Its red is what the renderer knows it by. See `worldZoneColor`.
    public static let zoneMarker = SIMD3<Float>(0.1, 0.3, 0.1)

    /// A white light with no shadow, the same in every world, and where it shines from.
    public static let fillStrength: Float = 0.7
    public static let fillDirection = SIMD3<Float>(3, 3, 6)
    /// The clouds glow in the colour of the horizon, this strongly.
    public static let cloudGlow: Float = 0.4

    /// How far a cube's shade may be from 1, either way.
    public static let landJitter: Float = 0.07
    public static let mountainJitter: Float = 0.04
    public static let cloudJitter: Float = 0.01
    public static let archJitter: Float = 0.05

    /// How rough a cube's surface is, from 0 to 1. The kerb has its own.
    public static let roughness: Float = 0.82
    /// How far the edges of a cube are turned to catch the light.
    public static let landBevel: Float = 0.6
    public static let mountainBevel: Float = 0.35
    public static let cloudBevel: Float = 0.4

    /// The land's palette, in the order of `WorldMaterial`. Place 0 is never read.
    public var palette: [VoxelColor] {
        var palette = [VoxelColor](repeating: VoxelColor(0), count: 29)
        func put(_ material: WorldMaterial, _ colours: [VoxelColor]) {
            for (shade, colour) in colours.prefix(material.shades).enumerated() {
                palette[Int(material.rawValue) + shade] = colour
            }
        }
        put(.grass, grass)
        put(.dirt, [dirt])
        put(.rock, rock)
        put(.sand, [sand])
        put(.road, road)
        put(.line, [WorldLook.line])
        put(.pine, pine)
        put(.leaf, leaf)
        put(.trunk, [trunk])
        put(.flower, flower)
        put(.wall, [WorldLook.wall])
        put(.roof, [WorldLook.roof])
        put(.house, [WorldLook.house])
        put(.window, [WorldLook.window])
        put(.post, [WorldLook.post])
        put(.snow, [WorldLook.snow])
        put(.birch, [WorldLook.birch])
        return palette
    }

    /// The mountains' palette in linear light, already mixed towards the fog:
    /// two rocks, the snow, and two shades of forest. Place 0 is never read.
    public var mountainPalette: [SIMD3<Float>] {
        let towards = fog.linear
        var palette = [SIMD3<Float>(0, 0, 0)]
        for colour in mountain.prefix(2) + [WorldLook.mountainSnow] + pine.prefix(2) {
            let from = colour.linear
            let share = palette.count == 3 ? mountainMix * 0.6 : mountainMix
            palette.append(from + (towards - from) * share)
        }
        return palette
    }

    /// The look of a world.
    public static func of(_ theme: WorldTheme) -> WorldLook {
        switch theme {
        case .lake: lake
        case .dusk: dusk
        case .alpine: alpine
        }
    }

    private static func colours(_ hexes: UInt32...) -> [VoxelColor] {
        hexes.map { VoxelColor($0) }
    }

    private static let lake = WorldLook(
        sky: colours(0x1668B8, 0x4FB0DD, 0xB5E0E6), fog: VoxelColor(0x9FCFDC), fogDensity: 0.0036,
        sun: VoxelColor(0xFFF0CF), sunStrength: 3.3, sunDirection: SIMD3(-0.72, 0.62, 0.42),
        skyLight: VoxelColor(0xBFE3FF), groundLight: VoxelColor(0x6F8F5A), skyLightStrength: 1.55,
        exposure: 1, sunDisc: nil,
        grass: colours(0x6FB03C, 0x82BF45, 0x5D9F3A), dirt: VoxelColor(0x9A7448),
        rock: colours(0x9BA3A3, 0x848E92), sand: VoxelColor(0xE6CF98),
        road: colours(0x4A5563, 0x515C6A, 0x454F5D),
        pine: colours(0x23694D, 0x2E7D55, 0x1C5A46), leaf: colours(0x93C23F, 0xB4CF4A, 0x78AD3A),
        trunk: VoxelColor(0x6D4A33), flower: colours(0xFFD84A, 0xFFFFFF, 0xFF8FA3),
        water: VoxelColor(0x1D9BB0), mountain: colours(0x3F7088, 0x346078), mountainMix: 0.3,
        snowLine: 0.62, rise: 9, drop: 7
    )

    private static let dusk = WorldLook(
        sky: colours(0x3B3A78, 0xD96F7C, 0xFFC27A), fog: VoxelColor(0xF0A07C), fogDensity: 0.0052,
        sun: VoxelColor(0xFFB56B), sunStrength: 4.2, sunDirection: SIMD3(-0.62, 0.34, -0.5),
        skyLight: VoxelColor(0xCDB4F0), groundLight: VoxelColor(0xA0708A), skyLightStrength: 2.7,
        exposure: 1.02, sunDisc: SIMD3(-0.34, 0.1, -1),
        grass: colours(0x7D8A3C, 0x94933F, 0x6A7A3D), dirt: VoxelColor(0x8A5A44),
        rock: colours(0x8D7F92, 0x74687F), sand: VoxelColor(0xE0A877),
        road: colours(0x4B4560, 0x534C68, 0x443F58),
        pine: colours(0x2D4A55, 0x365A5C, 0x274050), leaf: colours(0xE07B3A, 0xF09B3E, 0xC95F3C),
        trunk: VoxelColor(0x5A3A38), flower: colours(0xFFD27A, 0xFFB0A0, 0xFFF0D0),
        water: VoxelColor(0x8A5F95), mountain: colours(0x7A5788, 0x694C7C), mountainMix: 0.4,
        snowLine: 0.8, rise: 7, drop: 7
    )

    private static let alpine = WorldLook(
        sky: colours(0x1753A6, 0x5A9CD6, 0xC3D9E8), fog: VoxelColor(0xA9C3DC), fogDensity: 0.0034,
        sun: VoxelColor(0xFFF2DC), sunStrength: 3.5, sunDirection: SIMD3(-0.5, 0.7, 0.5),
        skyLight: VoxelColor(0xCFE2FF), groundLight: VoxelColor(0x8A8F98), skyLightStrength: 1.5,
        exposure: 0.98, sunDisc: nil,
        grass: colours(0x9AA653, 0xAAB15C, 0x87964C), dirt: VoxelColor(0x8B7560),
        rock: colours(0xA7A5A4, 0x8C8D93), sand: VoxelColor(0xB7AB94),
        road: colours(0x545B66, 0x5C636E, 0x4D545F),
        pine: colours(0x1F5548, 0x2A6653, 0x184840), leaf: colours(0xE3A534, 0xEEBB44, 0xCF8C2E),
        trunk: VoxelColor(0x5F4636), flower: colours(0xFFFFFF, 0xC9B3FF, 0xFFE27A),
        water: VoxelColor(0x4E8FB0), mountain: colours(0x556D8E, 0x475F80), mountainMix: 0.22,
        snowLine: 0.62, rise: 21, drop: 15
    )
}
