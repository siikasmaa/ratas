// A small renderer that needs no graphics card: triangles into a depth buffer, in the colours the
// package has already worked out. It is here to look at the world the package builds, on any
// computer, and is not what the app draws with.

import Foundation
import RatasKit

/// A corner of a triangle on its way to the picture.
struct Corner {
    /// Where it is, as seen from the camera: x right, y up, z towards the viewer.
    var seen: SIMD3<Float>
    /// Its colour as shown, in sRGB from 0 to 1.
    var color: SIMD3<Float>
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

struct Picture {
    let width: Int
    let height: Int
    var color: [SIMD3<Float>]
    var depth: [Float]

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        color = [SIMD3<Float>](repeating: .zero, count: width * height)
        depth = [Float](repeating: .infinity, count: width * height)
    }

    /// Draws a triangle.
    ///
    /// - Parameters:
    ///   - opacity: Less than 1 lets what is behind through, and leaves the depth as it was.
    ///   - far: Whether it is behind everything, like the sky.
    mutating func draw(_ a: Corner, _ b: Corner, _ c: Corner, lens: Lens, fog: Fog? = nil, opacity: Float = 1, far: Bool = false) {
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
                inside.append(Corner(seen: p.seen + (q.seen - p.seen) * t, color: p.color + (q.color - p.color) * t))
            }
        }
        guard inside.count >= 3 else { return }
        for i in 1..<(inside.count - 1) {
            fill(inside[0], inside[i], inside[i + 1], lens: lens, fog: fog, opacity: opacity, far: far)
        }
    }

    private mutating func fill(_ a: Corner, _ b: Corner, _ c: Corner, lens: Lens, fog: Fog?, opacity: Float, far: Bool) {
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
                var shown = (a.color * (w0 * p0.w) + b.color * (w1 * p1.w) + c.color * (w2 * p2.w)) / w
                if let fog, !far {
                    // The fog thickens with the square of the distance.
                    let clear = exp(-fog.density * fog.density * distance * distance)
                    shown = fog.color + (shown - fog.color) * clear
                }
                if opacity < 1 {
                    color[at] += (shown - color[at]) * opacity
                } else {
                    color[at] = shown
                    depth[at] = distance
                }
            }
        }
    }

    /// The picture as a PPM file, made smaller by a whole number of times each way to smooth its edges.
    func ppm(smaller by: Int = 1) -> Data {
        let (w, h) = (width / by, height / by)
        var bytes = [UInt8]()
        bytes.reserveCapacity(w * h * 3)
        for y in 0..<h {
            for x in 0..<w {
                var sum = SIMD3<Float>.zero
                for dy in 0..<by {
                    for dx in 0..<by { sum += color[x * by + dx + (y * by + dy) * width] }
                }
                let mean = sum / Float(by * by)
                for channel in [mean.x, mean.y, mean.z] {
                    bytes.append(UInt8((min(1, max(0, channel)) * 255).rounded()))
                }
            }
        }
        var data = Data("P6\n\(w) \(h)\n255\n".utf8)
        data.append(contentsOf: bytes)
        return data
    }
}
