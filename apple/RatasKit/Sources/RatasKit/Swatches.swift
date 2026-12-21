// The light of a world, and the colours of a mesh as a small picture a renderer can read them from.
//
// The canvas shades each corner of each cube in its own shader. A renderer without one can still
// show the same colours: every colour a cube's face can have is worked out here once, lit and put
// through the tone curve, and laid out in a picture, and each corner of the mesh is given its place
// in it. See "How the world looks" in docs/cycling-app.md.

import Foundation

/// The light that falls on a world: a sun, the sky above, the ground below, and a weak fill.
public struct WorldLight: Sendable {
    /// Towards the sun.
    public var sunDirection: SIMD3<Float>
    /// The sun's colour in linear light, times its strength.
    public var sun: SIMD3<Float>
    /// The light from above and from below, in linear light, times its strength.
    public var sky: SIMD3<Float>
    public var ground: SIMD3<Float>
    /// Towards the fill, which is white, and its strength.
    public var fillDirection: SIMD3<Float>
    public var fill: Float
    public var exposure: Float

    public init(
        sunDirection: SIMD3<Float>, sun: SIMD3<Float>, sky: SIMD3<Float>, ground: SIMD3<Float>,
        fillDirection: SIMD3<Float> = SIMD3(3, 3, 6), fill: Float = 0.7, exposure: Float = 1
    ) {
        self.sunDirection = WorldLight.unit(sunDirection)
        self.sun = sun
        self.sky = sky
        self.ground = ground
        self.fillDirection = WorldLight.unit(fillDirection)
        self.fill = fill
        self.exposure = exposure
    }

    private static func unit(_ v: SIMD3<Float>) -> SIMD3<Float> {
        let length = (v.x * v.x + v.y * v.y + v.z * v.z).squareRoot()
        return length > 0 ? v / length : v
    }

    private static func facing(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
        max(0, a.x * b.x + a.y * b.y + a.z * b.z)
    }

    /// The light a face gives back, by where it looks. There is no shine in this: the canvas's
    /// surfaces also give a little of the sun back like a mirror, by where the camera is.
    ///
    /// - Parameters:
    ///   - color: The face's colour in linear light.
    ///   - glow: The light the face gives off itself, whatever falls on it.
    ///   - sunlight: How much of the sun reaches the face, from 0 in shadow to 1. The sky, the
    ///     ground and the fill light a face in shadow as they do any other.
    public func lit(
        _ color: SIMD3<Float>, normal: SIMD3<Float>, glow: SIMD3<Float> = .zero, sunlight: Float = 1
    ) -> SIMD3<Float> {
        let above = normal.y * 0.5 + 0.5
        let around = ground + (sky - ground) * above
        let falling = sun * (WorldLight.facing(normal, sunDirection) * sunlight) + around
            + SIMD3<Float>(repeating: fill * WorldLight.facing(normal, fillDirection))
        // A surface that scatters light evenly gives back one part in pi of what falls on it.
        return color * falling / Float.pi + glow
    }

    /// A lit colour as it is shown: exposed, through the tone curve, and written as sRGB from 0 to 1.
    public func shown(_ lit: SIMD3<Float>) -> SIMD3<Float> {
        let toned = WorldLight.filmic(lit * exposure)
        func written(_ v: Float) -> Float {
            let c = min(1, max(0, v))
            return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055
        }
        return SIMD3(written(toned.x), written(toned.y), written(toned.z))
    }

    /// The ACES filmic tone curve, as the canvas's renderer fits it.
    public static func filmic(_ color: SIMD3<Float>) -> SIMD3<Float> {
        let c = color / 0.6
        let a = SIMD3<Float>(
            0.59719 * c.x + 0.35458 * c.y + 0.04823 * c.z,
            0.07600 * c.x + 0.90834 * c.y + 0.01566 * c.z,
            0.02840 * c.x + 0.13383 * c.y + 0.83777 * c.z)
        func fit(_ v: Float) -> Float {
            (v * (v + 0.0245786) - 0.000090537) / (v * (0.983729 * v + 0.4329510) + 0.238081)
        }
        let b = SIMD3<Float>(fit(a.x), fit(a.y), fit(a.z))
        return SIMD3<Float>(
            1.60475 * b.x - 0.53108 * b.y - 0.07367 * b.z,
            -0.10208 * b.x + 1.10813 * b.y - 0.00605 * b.z,
            -0.00327 * b.x - 0.07276 * b.y + 1.07602 * b.z)
    }
}

/// A picture a renderer reads colours from.
public struct WorldPicture: Hashable, Sendable {
    public let width: Int
    public let height: Int
    /// Red, green, blue and alpha for each pixel, a byte each, in sRGB, the top row first.
    public let pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    /// The colour at a place, across and down from 0 to 1, with the four pixels around it mixed
    /// as a renderer does. Beyond the edge it is the edge's colour.
    public func color(at place: SIMD2<Float>) -> SIMD3<Float> {
        func around(_ along: Float, _ count: Int) -> (Int, Int, Float) {
            let at = along * Float(count) - 0.5
            let low = at.rounded(.down)
            let first = min(count - 1, max(0, Int(low)))
            let second = min(count - 1, max(0, Int(low) + 1))
            return (first, second, at - low)
        }
        let (x0, x1, tx) = around(place.x, width)
        let (y0, y1, ty) = around(place.y, height)
        func pixel(_ x: Int, _ y: Int) -> SIMD3<Float> {
            let at = (x + y * width) * 4
            return SIMD3(Float(pixels[at]), Float(pixels[at + 1]), Float(pixels[at + 2])) / 255
        }
        let upper = pixel(x0, y0) + (pixel(x1, y0) - pixel(x0, y0)) * tx
        let lower = pixel(x0, y1) + (pixel(x1, y1) - pixel(x0, y1)) * tx
        return upper + (lower - upper) * ty
    }
}

/// Every colour the faces of a mesh can have, as a picture, and where in it each corner reads its own.
///
/// Across the picture is a column for each colour of the palette in each of a few shades. Down it,
/// for each of the six ways a face can look, is that colour from a corner in the open to the darkest
/// corner. The lower half is the upper half upside down, so that it does not matter which way up a
/// renderer takes a picture to be.
///
/// A mesh that takes shadows has four pixels across for each column: in the sun, in shadow, in
/// shadow and in the sun again. A corner reads between the first two, by how much of the sun it
/// has lost.
public struct VoxelSwatches: Sendable {
    public let picture: WorldPicture
    public var width: Int { picture.width }
    public var height: Int { picture.height }
    public var pixels: [UInt8] { picture.pixels }

    private let shades: Int
    private let jitter: Float
    /// How many pixels across a column is.
    private let across: Int

    /// The six ways a face can look, in the order of the rows.
    public static let normals: [SIMD3<Float>] = [
        SIMD3(1, 0, 0), SIMD3(-1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, -1, 0), SIMD3(0, 0, 1), SIMD3(0, 0, -1),
    ]

    /// - Parameters:
    ///   - palette: The colours of the mesh's cells in linear light. Place 0 is never read.
    ///   - jitter: How far a cube's shade may be from 1, either way, as the mesh was made with.
    ///   - light: What falls on the faces. Without it the colours are as they are written.
    ///   - shades: How many shades of each colour there are to choose from.
    ///   - glow: The light every face gives off itself, as the clouds do.
    ///   - takesLight: Whether the light falls on the faces. If not, they only go through the tone curve.
    ///   - zone: The colour of a power zone in linear light. The colours that are there to be
    ///     replaced by it are, and glow with it. See `worldZoneColor`.
    ///   - shadows: Whether the corners of the mesh say how much of the sun they have lost.
    ///   - sunlight: How much of the sun reaches the whole mesh, from 0 to 1, as when a rider is
    ///     under a tree.
    public init(
        palette: [SIMD3<Float>], jitter: Float, light: WorldLight?, shades: Int = 16, glow: SIMD3<Float> = .zero,
        zone: SIMD3<Float>? = nil, takesLight: Bool = true, shadows: Bool = false, sunlight: Float = 1
    ) {
        let shades = max(1, jitter > 0 ? shades : 1)
        self.shades = shades
        self.jitter = jitter
        across = shadows ? 4 : 1
        let width = max(1, palette.count) * shades * across
        let height = VoxelSwatches.normals.count * 4 * 2
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        let darkest = voxelOcclusion.first ?? 0.5
        let suns: [Float] = shadows ? [sunlight, 0, 0, sunlight] : [sunlight]
        for (slot, colour) in palette.enumerated() {
            for step in 0..<shades {
                let shade = shades == 1 ? 1 : 1 + (Float(step) / Float(shades - 1) * 2 - 1) * jitter
                for (side, normal) in VoxelSwatches.normals.enumerated() {
                    // Four pixels to a way of looking: open, darkest, darkest, open. A corner reads between the first two.
                    for (row, keeps) in [1, darkest, darkest, 1].enumerated() {
                        // The mesher lets no channel of a corner's colour past 1.
                        let scaled = colour * (shade * keeps)
                        var face = SIMD3<Float>(min(1, scaled.x), min(1, scaled.y), min(1, scaled.z))
                        var given = glow
                        if let zone {
                            let marked = worldZoneColor(face, zone: zone)
                            if marked != face { given += marked * worldZoneGlow }
                            face = marked
                        }
                        for (shadow, sun) in suns.enumerated() {
                            let lit = takesLight
                                ? light?.lit(face, normal: normal, glow: given, sunlight: sun) ?? face + given : face + given
                            let shown = light?.shown(lit) ?? VoxelSwatches.written(lit)
                            let y = side * 4 + row
                            for line in [y, height - 1 - y] {
                                let at = ((slot * shades + step) * across + shadow + line * width) * 4
                                pixels[at] = UInt8((shown.x * 255).rounded())
                                pixels[at + 1] = UInt8((shown.y * 255).rounded())
                                pixels[at + 2] = UInt8((shown.z * 255).rounded())
                            }
                        }
                    }
                }
            }
        }
        picture = WorldPicture(width: width, height: height, pixels: pixels)
    }

    private static func written(_ linear: SIMD3<Float>) -> SIMD3<Float> {
        func written(_ v: Float) -> Float {
            let c = min(1, max(0, v))
            return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055
        }
        return SIMD3(written(linear.x), written(linear.y), written(linear.z))
    }

    /// Where a corner reads its colour, across and down the picture from 0 to 1.
    ///
    /// - Parameters:
    ///   - slot: The cell's place in the palette.
    ///   - shade: The cube's shade, near 1.
    ///   - side: Which way the face looks, as a place in `normals`.
    ///   - keeps: How much of the light the corner keeps, from the darkest corner's share to 1.
    ///   - shadow: How much of the sun the corner has lost, from 0 to 1. A picture without shadows has none to show.
    public func place(slot: Int, shade: Float, side: Int, keeps: Float, shadow: Float = 0) -> SIMD2<Float> {
        let step = shades == 1 || jitter <= 0
            ? 0 : Int(((shade - (1 - jitter)) / (2 * jitter) * Float(shades - 1)).rounded())
        let column = slot * shades + min(shades - 1, max(0, step))
        let darkest = voxelOcclusion.first ?? 0.5
        let dark = min(1, max(0, (1 - keeps) / (1 - darkest)))
        let shaded = across > 1 ? min(1, max(0, shadow)) : 0
        return SIMD2(
            (Float(column * across) + 0.5 + shaded) / Float(width), (Float(side * 4) + 0.5 + dark) / Float(height))
    }

    /// Where each corner of a mesh reads its colour.
    public func places(of mesh: VoxelMesh) -> [SIMD2<Float>] {
        mesh.positions.indices.map { corner in
            let normal = mesh.normals[corner]
            // A face that has been turned reads as the way of looking nearest its own.
            var side = 0
            var nearest = -Float.infinity
            for (index, way) in VoxelSwatches.normals.enumerated() {
                let along = way.x * normal.x + way.y * normal.y + way.z * normal.z
                if along > nearest { (side, nearest) = (index, along) }
            }
            return place(
                slot: Int(mesh.slots[corner]), shade: mesh.shades[corner], side: side,
                keeps: voxelOcclusion[Int(mesh.occlusion[corner])], shadow: mesh.shadows[corner])
        }
    }

    /// The colour at a place, with the pixels around it mixed as a renderer does. For tests.
    public func color(at place: SIMD2<Float>) -> SIMD3<Float> {
        picture.color(at: place)
    }
}

extension WorldLook {
    /// The light of this world.
    public var light: WorldLight {
        WorldLight(
            sunDirection: sunDirection, sun: sun.linear * sunStrength, sky: skyLight.linear * skyLightStrength,
            ground: groundLight.linear * skyLightStrength, fillDirection: WorldLook.fillDirection,
            fill: WorldLook.fillStrength, exposure: exposure)
    }

    /// The sky's colour in linear light, before the tone curve, by how high one looks: the height of
    /// a point one unit away, from -1 straight down to 1 straight up. The sun's disc is not in it.
    public func skyColor(height: Float) -> SIMD3<Float> {
        func step(_ a: Float, _ b: Float, _ x: Float) -> Float {
            let t = min(1, max(0, (x - a) / (b - a)))
            return t * t * (3 - 2 * t)
        }
        func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> { a + (b - a) * t }
        let (zenith, middle, horizon) = (sky[0].linear, sky[1].linear, sky[2].linear)
        var colour = mix(mix(fog.linear, horizon, 0.4), horizon, step(0, 0.05, height))
        colour = mix(colour, middle, step(0.03, 0.17, height))
        colour = mix(colour, zenith, step(0.13, 0.5, height))
        return colour * 0.84
    }
}

/// The sky as a renderer without a shader of its own can show it: the inside of a dome, and a
/// picture one pixel wide that runs from straight up at the top to just under the horizon in the
/// middle. The lower half is the upper half upside down, as in `VoxelSwatches`.
public struct WorldSky: Sendable {
    /// How far below the horizon the picture and the dome begin, as a height one unit away.
    public static let lowest: Float = -0.2
    /// The canvas's sky is a ball of this radius, in metres, that goes where the camera goes.
    public static let radius: Float = 1200

    /// Red, green, blue and alpha, a byte each, in sRGB, the top row first. One pixel wide.
    public let pixels: [UInt8]
    public let height: Int
    public var width: Int { 1 }

    /// The corners of the dome, a unit from its middle, and where each reads its colour.
    public let positions: [SIMD3<Float>]
    public let places: [SIMD2<Float>]
    /// Triangles that face inwards.
    public let indices: [UInt32]

    public init(look: WorldLook, rows: Int = 256, around: Int = 24, rings: Int = 24) {
        let light = look.light
        var pixels = [UInt8](repeating: 255, count: rows * 2 * 4)
        for row in 0..<rows {
            let shown = light.shown(look.skyColor(height: WorldSky.height(row: row, of: rows)))
            for line in [row, rows * 2 - 1 - row] {
                pixels[line * 4] = UInt8((shown.x * 255).rounded())
                pixels[line * 4 + 1] = UInt8((shown.y * 255).rounded())
                pixels[line * 4 + 2] = UInt8((shown.z * 255).rounded())
            }
        }
        self.pixels = pixels
        height = rows * 2

        // Rings at even steps of height, closer together near the horizon where the colour changes.
        var positions = [SIMD3<Float>]()
        var places = [SIMD2<Float>]()
        var indices = [UInt32]()
        for ring in 0...rings {
            let share = Float(ring) / Float(rings)
            let y = WorldSky.lowest + (1 - WorldSky.lowest) * share * share
            let across = max(0, 1 - y * y).squareRoot()
            for step in 0...around {
                let turn = Float(step) / Float(around) * 2 * Float.pi
                positions.append(SIMD3(across * sin(turn), y, -across * cos(turn)))
                places.append(WorldSky.place(height: y, rows: rows))
            }
        }
        let row = UInt32(around + 1)
        for ring in 0..<UInt32(rings) {
            for step in 0..<UInt32(around) {
                let a = ring * row + step
                let (b, c, d) = (a + 1, a + row, a + row + 1)
                indices += [a, b, d, a, d, c]
            }
        }
        self.positions = positions
        self.places = places
        self.indices = indices
    }

    /// The height a row of the upper half of the picture is the colour of. Row 0 is straight up.
    static func height(row: Int, of rows: Int) -> Float {
        1 - (Float(row) + 0.5) / Float(rows) * (1 - lowest)
    }

    /// Where the colour of a height is read, across and down the picture from 0 to 1.
    ///
    /// - Parameter rows: The rows of the upper half of the picture.
    public static func place(height: Float, rows: Int) -> SIMD2<Float> {
        let down = (1 - height) / (1 - lowest) * Float(rows)
        return SIMD2(0.5, min(Float(rows) - 0.5, max(0.5, down)) / Float(rows * 2))
    }

    /// The colour at a place, with the pixels above and below mixed as a renderer does.
    public func color(at place: SIMD2<Float>) -> SIMD3<Float> {
        let down = place.y * Float(height) - 0.5
        let y0 = min(height - 1, max(0, Int(down.rounded(.down))))
        let y1 = min(height - 1, y0 + 1)
        let t = min(1, max(0, down - Float(y0)))
        func pixel(_ y: Int) -> SIMD3<Float> {
            SIMD3(Float(pixels[y * 4]), Float(pixels[y * 4 + 1]), Float(pixels[y * 4 + 2])) / 255
        }
        return pixel(y0) + (pixel(y1) - pixel(y0)) * t
    }
}
