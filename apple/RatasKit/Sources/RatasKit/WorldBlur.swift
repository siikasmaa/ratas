// The blur of speed, and the darkening of the picture's corners. See "How the world looks" in
// docs/cycling-app.md.
//
// The canvas draws the world without the riders, and then smears each point of that picture along
// the way the point went while a shutter was open: a point near the camera goes far across the
// picture, one far away hardly moves. The riders are drawn over it afterwards and stay sharp.
// These are its numbers and its arithmetic, for whatever draws the picture.

import Foundation

public enum WorldBlur {
    /// How long the shutter is open, in seconds.
    public static let shutter = 0.03
    /// How many places along the smear the picture is read at.
    public static let samples = 14
    /// The longest smear, as a share of the picture's width and height.
    public static let longest: Float = 0.11
    /// A point that would come nearer the camera than this, in metres, is not smeared.
    public static let nearest: Float = 0.2
    /// How much darker the picture is at a corner than in the middle, as a share of the square
    /// of the way there: the corners keep three quarters of their light.
    ///
    /// The canvas smears and darkens before its tone curve. The pictures here are already
    /// through the curve, so a bright thing in a corner comes out a little darker than the
    /// canvas's: the cream kerb in the sun by 16 in 255 at the very corner.
    public static let vignette: Float = 0.5

    /// The room a rider takes on the road: this far to either side of where the rider is, from
    /// this height to that one, and this far ahead and behind, in metres. A renderer that smears
    /// the whole picture at once leaves what is in this room as it is. The room starts above the
    /// road, so the rider's shadow is smeared with the road it lies on.
    public static let riderRoom = (side: Float(0.55), low: Float(0.03), high: Float(2), along: Float(1.05))

    /// Under the room, where a tyre meets the road: this far to either side of the rider's line
    /// and this far ahead of and behind the middle of each wheel. The foot of a tyre stays sharp
    /// with the rest of it, and with it the bit of road and shadow it stands on.
    public static let tyreRoom = (side: Float(0.1), along: Float(0.21))
    /// Where the middles of the rear and the front wheel are along the road, from where the rider is.
    public static let wheels = (rear: Float(RiderModel.rearWheel.z), front: Float(RiderModel.frontWheel.z))

    /// Whether a place is in a rider's room, or under it at the foot of a tyre.
    ///
    /// - Parameter rider: Where the rider is on the road.
    public static func isInRoom(_ place: SIMD3<Float>, of rider: SIMD3<Float>) -> Bool {
        let from = place - rider
        guard from.y <= riderRoom.high else { return false }
        if from.y >= riderRoom.low {
            return abs(from.x) <= riderRoom.side && abs(from.z) <= riderRoom.along
        }
        return abs(from.x) <= tyreRoom.side
            && (abs(from.z - wheels.rear) <= tyreRoom.along || abs(from.z - wheels.front) <= tyreRoom.along)
    }

    /// Nothing further from the camera than this, in metres, is smeared: the sky, which goes
    /// where the camera goes. The mountains and the clouds are nearer.
    public static let farthest = WorldSky.radius * 0.95

    /// How far the world goes past the rider while the shutter is open, in metres.
    ///
    /// - Parameter speed: In km/h.
    public static func travel(speed: Double) -> Float {
        Float(speed / 3.6 * shutter)
    }

    /// The same as the camera sees it: x to the right, y up, z towards the viewer. The world
    /// comes towards the rider along z.
    ///
    /// - Parameters:
    ///   - right: Where the camera's right points in the world, and so on.
    public static func travel(speed: Double, right: SIMD3<Float>, up: SIMD3<Float>, back: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3(right.z, up.z, back.z) * travel(speed: speed)
    }

    /// Where a point is in the picture, across and down from 0 to 1.
    ///
    /// - Parameters:
    ///   - seen: The point as the camera sees it. It has to be in front of the camera.
    ///   - focal: The distance to the picture, in half-heights of it.
    ///   - aspect: The picture's width over its height.
    public static func place(of seen: SIMD3<Float>, focal: Float, aspect: Float) -> SIMD2<Float> {
        let away = -seen.z
        return SIMD2(0.5 + seen.x * focal / (aspect * away) * 0.5, 0.5 - seen.y * focal / away * 0.5)
    }

    /// How far across the picture a point smears, and which way: from where it is to where it is
    /// when the shutter closes.
    ///
    /// - Parameter travel: How far the world went, as the camera sees it. See `travel(speed:right:up:back:)`.
    public static func smear(of seen: SIMD3<Float>, travel: SIMD3<Float>, focal: Float, aspect: Float) -> SIMD2<Float> {
        let moved = seen + travel
        guard -seen.z > 0, -moved.z > nearest else { return .zero }
        var step = place(of: moved, focal: focal, aspect: aspect) - place(of: seen, focal: focal, aspect: aspect)
        let length = (step.x * step.x + step.y * step.y).squareRoot()
        step *= min(1, longest / max(length, 1e-5))
        return step
    }

    /// A number from 0 up to 1 for each pixel, so that the places a smear is read at are not the
    /// same from one pixel to the next and no bands show.
    public static func jitter(x: Int, y: Int) -> Float {
        let inner = (Float(x) + 0.5) * 0.06711056 + (Float(y) + 0.5) * 0.00583715
        let outer = 52.9829189 * (inner - inner.rounded(.down))
        return outer - outer.rounded(.down)
    }

    /// How far along the smear a sample is read, from half of it behind the point to half of it ahead.
    public static func share(sample: Int, jitter: Float) -> Float {
        (Float(sample) + jitter) / Float(samples) - 0.5
    }

    /// How much of its light a place in the picture keeps, by how far it is from the middle.
    public static func light(at place: SIMD2<Float>) -> Float {
        let out = place - SIMD2(0.5, 0.5)
        return 1 - (out.x * out.x + out.y * out.y) * vignette
    }
}
