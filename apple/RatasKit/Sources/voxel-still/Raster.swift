// A small renderer that needs no graphics card: triangles into a depth buffer, in the colours the
// package has already worked out. It is here to look at the world the package builds, on any
// computer, and is not what the app draws with.

import Foundation
import RatasKit

/// A corner of a triangle on its way to the picture.
struct Corner {
    /// Where it is, as seen from the camera: x right, y up, z towards the viewer.
    var seen: SIMD3<Float>
    /// Where it reads its colour in its piece's picture.
    var place: SIMD2<Float>
}

/// Fog, for seeing what the world would look like with it. The app does not draw any yet.
struct Fog {
    var color: SIMD3<Float>
    var density: Float
}

struct Lens {
    var position: SIMD3<Float>
    var right: SIMD3<Float>
    var up: SIMD3<Float>
    var back: SIMD3<Float>
    /// The distance to the picture, in half-heights of it.
    var focal: Float
    let near: Float = 0.3

    /// - Parameter fieldOfView: Degrees from the top of the picture to the bottom.
    init(position: SIMD3<Float>, target: SIMD3<Float>, fieldOfView: Float) {
        self.position = position
        let forward = normalize(target - position)
        right = normalize(cross(forward, SIMD3(0, 1, 0)))
        up = cross(right, forward)
        back = -forward
        focal = 1 / tan(fieldOfView * .pi / 360)
    }

    func seen(_ point: SIMD3<Float>) -> SIMD3<Float> {
        let d = point - position
        return SIMD3(dot(d, right), dot(d, up), dot(d, back))
    }
}

func dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float { a.x * b.x + a.y * b.y + a.z * b.z }

func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
    SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}

func normalize(_ a: SIMD3<Float>) -> SIMD3<Float> {
    let length = dot(a, a).squareRoot()
    return length > 0 ? a / length : a
}

/// How a triangle is put into the picture.
enum Paint {
    /// In the colours of its picture, at an opacity. 1 hides what is behind it.
    case picture(WorldPicture, opacity: Float)
    /// As a shadow: what is there is darkened, once for each place however many triangles cover it.
    case shadow(Float)
}

struct Picture {
    let width: Int
    let height: Int
    /// The colour of each place in sRGB from 0 to 1, times how much of the place is covered.
    var color: [SIMD3<Float>]
    /// How much of each place is covered, from 0 to 1.
    var cover: [Float]
    /// How far away what is seen at each place is.
    var depth: [Float]
    private var shaded: [Bool]

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        color = [SIMD3<Float>](repeating: .zero, count: width * height)
        cover = [Float](repeating: 0, count: width * height)
        depth = [Float](repeating: .infinity, count: width * height)
        shaded = [Bool](repeating: false, count: width * height)
    }

    /// Draws a triangle.
    ///
    /// - Parameter far: Whether it is behind everything, like the sky.
    mutating func draw(_ a: Corner, _ b: Corner, _ c: Corner, lens: Lens, paint: Paint, fog: Fog? = nil, far: Bool = false) {
        // Cut away what is behind the camera.
        var inside: [Corner] = []
        let corners = [a, b, c]
        for i in 0..<3 {
            let p = corners[i]
            let q = corners[(i + 1) % 3]
            let pIn = p.seen.z < -lens.near
            let qIn = q.seen.z < -lens.near
            if pIn { inside.append(p) }
            if pIn != qIn {
                let t = (-lens.near - p.seen.z) / (q.seen.z - p.seen.z)
                inside.append(Corner(seen: p.seen + (q.seen - p.seen) * t, place: p.place + (q.place - p.place) * t))
            }
        }
        guard inside.count >= 3 else { return }
        for i in 1..<(inside.count - 1) {
            fill(inside[0], inside[i], inside[i + 1], lens: lens, paint: paint, fog: fog, far: far)
        }
    }

    private mutating func fill(_ a: Corner, _ b: Corner, _ c: Corner, lens: Lens, paint: Paint, fog: Fog?, far: Bool) {
        let half = Float(height) / 2
        func place(_ corner: Corner) -> (x: Float, y: Float, w: Float) {
            let w = 1 / -corner.seen.z
            return (Float(width) / 2 + corner.seen.x * w * lens.focal * half, half - corner.seen.y * w * lens.focal * half, w)
        }
        let (p0, p1, p2) = (place(a), place(b), place(c))
        let area = (p1.x - p0.x) * (p2.y - p0.y) - (p2.x - p0.x) * (p1.y - p0.y)
        guard abs(area) > 1e-9 else { return }
        let minX = max(0, Int(min(p0.x, p1.x, p2.x).rounded(.down)))
        let maxX = min(width - 1, Int(max(p0.x, p1.x, p2.x).rounded(.up)))
        let minY = max(0, Int(min(p0.y, p1.y, p2.y).rounded(.down)))
        let maxY = min(height - 1, Int(max(p0.y, p1.y, p2.y).rounded(.up)))
        guard minX <= maxX, minY <= maxY else { return }
        for y in minY...maxY {
            for x in minX...maxX {
                let px = Float(x) + 0.5
                let py = Float(y) + 0.5
                let w0 = ((p1.x - px) * (p2.y - py) - (p2.x - px) * (p1.y - py)) / area
                let w1 = ((p2.x - px) * (p0.y - py) - (p0.x - px) * (p2.y - py)) / area
                let w2 = 1 - w0 - w1
                guard w0 >= 0, w1 >= 0, w2 >= 0 else { continue }
                let w = w0 * p0.w + w1 * p1.w + w2 * p2.w
                let distance = far ? Float.greatestFiniteMagnitude : 1 / w
                let at = x + y * width
                guard distance < depth[at] else { continue }
                switch paint {
                case .shadow(let opacity):
                    if !shaded[at] {
                        shaded[at] = true
                        // Darkened in linear light, as a renderer mixes colours.
                        color[at] = written(VoxelColor.linear(color[at]) * (1 - opacity))
                    }
                case .picture(let picture, let opacity):
                    let read = (a.place * (w0 * p0.w) + b.place * (w1 * p1.w) + c.place * (w2 * p2.w)) / w
                    var shown = picture.color(at: read)
                    if let fog, !far {
                        // The fog thickens with the square of the distance.
                        let clear = exp(-fog.density * fog.density * distance * distance)
                        shown = fog.color + (shown - fog.color) * clear
                    }
                    if opacity < 1 {
                        color[at] = color[at] * (1 - opacity) + shown * opacity
                        cover[at] = cover[at] * (1 - opacity) + opacity
                    } else {
                        color[at] = shown
                        cover[at] = 1
                        depth[at] = distance
                    }
                }
            }
        }
    }

    /// The picture made smaller by a whole number of times each way, to smooth its edges. The
    /// depth of a place is that of its nearest part.
    func smaller(by: Int) -> Picture {
        var small = Picture(width: width / by, height: height / by)
        for y in 0..<small.height {
            for x in 0..<small.width {
                var sum = SIMD3<Float>.zero
                var covered: Float = 0
                var nearest = Float.infinity
                for dy in 0..<by {
                    for dx in 0..<by {
                        let at = x * by + dx + (y * by + dy) * width
                        sum += color[at]
                        covered += cover[at]
                        nearest = min(nearest, depth[at])
                    }
                }
                small.color[x + y * small.width] = sum / Float(by * by)
                small.cover[x + y * small.width] = covered / Float(by * by)
                small.depth[x + y * small.width] = nearest
            }
        }
        return small
    }

    /// The picture smeared by speed and darkened towards its corners, as `WorldBlur` says.
    ///
    /// - Parameter travel: How far the world went while the shutter was open, as the camera sees it.
    func blurred(lens: Lens, travel: SIMD3<Float>) -> Picture {
        var out = self
        let aspect = Float(width) / Float(height)
        let linear = color.map { VoxelColor.linear($0) }
        func read(_ place: SIMD2<Float>) -> SIMD3<Float> {
            let x = min(Float(width - 1), max(0, place.x * Float(width) - 0.5))
            let y = min(Float(height - 1), max(0, place.y * Float(height) - 0.5))
            let (x0, y0) = (Int(x), Int(y))
            let (x1, y1) = (min(width - 1, x0 + 1), min(height - 1, y0 + 1))
            let (tx, ty) = (x - Float(x0), y - Float(y0))
            let upper = linear[x0 + y0 * width] + (linear[x1 + y0 * width] - linear[x0 + y0 * width]) * tx
            let lower = linear[x0 + y1 * width] + (linear[x1 + y1 * width] - linear[x0 + y1 * width]) * tx
            return upper + (lower - upper) * ty
        }
        for y in 0..<height {
            for x in 0..<width {
                let at = x + y * width
                let place = SIMD2((Float(x) + 0.5) / Float(width), (Float(y) + 0.5) / Float(height))
                var step = SIMD2<Float>.zero
                if depth[at] < 1e30 {
                    // Where the point is, from where in the picture it is and how far away.
                    let away = depth[at]
                    let seen = SIMD3(
                        (place.x - 0.5) * 2 * aspect * away / lens.focal, (0.5 - place.y) * 2 * away / lens.focal, -away)
                    // The sky has no distance here. What else is very far is left out with it.
                    if (seen.x * seen.x + seen.y * seen.y + seen.z * seen.z).squareRoot() <= WorldBlur.farthest {
                        step = WorldBlur.smear(of: seen, travel: travel, focal: lens.focal, aspect: aspect)
                    }
                }
                let jitter = WorldBlur.jitter(x: x, y: height - 1 - y)
                var sum = SIMD3<Float>.zero
                for sample in 0..<WorldBlur.samples {
                    sum += read(place + step * WorldBlur.share(sample: sample, jitter: jitter))
                }
                out.color[at] = written(sum / Float(WorldBlur.samples) * WorldBlur.light(at: place))
            }
        }
        return out
    }

    /// Lays another picture over this one, where the other is covered.
    mutating func lay(_ over: Picture) {
        for at in color.indices {
            color[at] = color[at] * (1 - over.cover[at]) + over.color[at]
        }
    }

    /// The picture as a PPM file.
    func ppm() -> Data {
        var bytes = [UInt8]()
        bytes.reserveCapacity(width * height * 3)
        for pixel in color {
            for channel in [pixel.x, pixel.y, pixel.z] {
                bytes.append(UInt8((min(1, max(0, channel)) * 255).rounded()))
            }
        }
        var data = Data("P6\n\(width) \(height)\n255\n".utf8)
        data.append(contentsOf: bytes)
        return data
    }
}

/// A colour in linear light, written as sRGB from 0 to 1.
func written(_ linear: SIMD3<Float>) -> SIMD3<Float> {
    func curve(_ v: Float) -> Float {
        let c = min(1, max(0, v))
        return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055
    }
    return SIMD3(curve(linear.x), curve(linear.y), curve(linear.z))
}
