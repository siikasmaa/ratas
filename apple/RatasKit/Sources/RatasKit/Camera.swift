// Where the ride is seen from, and what speed does to the view.
// The numbers are the canvas's. See "How the world looks" in docs/cycling-app.md.
//
// The rider is at the origin and looks down -z. x is to the rider's right and y is up.

import Foundation

public struct RideCamera: Equatable, Sendable {
    public var name: String
    /// Metres to the rider's right, above the road and behind the rider.
    public var right: Float
    public var up: Float
    public var back: Float
    /// The point looked at: metres to the rider's left, above the road and ahead.
    public var lookLeft: Float
    public var lookUp: Float
    public var lookAhead: Float
    /// Degrees from the top of the picture to the bottom.
    public var fieldOfView: Float

    public init(
        _ name: String, right: Float, up: Float, back: Float, lookLeft: Float, lookUp: Float, lookAhead: Float,
        fieldOfView: Float
    ) {
        self.name = name
        self.right = right
        self.up = up
        self.back = back
        self.lookLeft = lookLeft
        self.lookUp = lookUp
        self.lookAhead = lookAhead
        self.fieldOfView = fieldOfView
    }

    /// The Apple TV's threshold artboard.
    public static let appleTV = RideCamera(
        "Apple TV", right: 1.2, up: 2.15, back: 4.9, lookLeft: 1.35, lookUp: 0.3, lookAhead: 6, fieldOfView: 48)
    /// The Apple TV's sprint and climb artboards: the same camera, aimed a little higher and a little lower.
    public static let sprint = RideCamera(
        "Sprint", right: 1.2, up: 2.15, back: 4.9, lookLeft: 1.35, lookUp: 0.35, lookAhead: 6, fieldOfView: 48)
    public static let climb = RideCamera(
        "Climb", right: 1.2, up: 2.15, back: 4.9, lookLeft: 1.35, lookUp: -0.15, lookAhead: 6, fieldOfView: 48)
    /// The iPad's three views, in the order the button goes through them. It starts in the first.
    public static let close = RideCamera(
        "Close view", right: 1.2, up: 2.15, back: 5.6, lookLeft: 1.35, lookUp: 0.2, lookAhead: 6, fieldOfView: 50)
    public static let low = RideCamera(
        "Low view", right: 1.5, up: 0.95, back: 4.3, lookLeft: 1.5, lookUp: 0.35, lookAhead: 6, fieldOfView: 54)
    public static let high = RideCamera(
        "High view", right: 3.2, up: 5.2, back: 9.5, lookLeft: 1.2, lookUp: -2.2, lookAhead: 8, fieldOfView: 48)
    public static let touchViews = [close, low, high]

    public var position: SIMD3<Float> {
        SIMD3(right, up, back)
    }

    public var target: SIMD3<Float> {
        SIMD3(-lookLeft, lookUp, -lookAhead)
    }

    /// How much of the feel of speed there is: none up to 28 km/h, all of it from 60.
    public static func rush(speed: Double) -> Float {
        let t = Float(min(1, max(0, (speed - 28) / (60 - 28))))
        return t * t * (3 - 2 * t)
    }

    /// The most the view widens, in degrees, and the most the camera moves in, in metres.
    public static let widening: Float = 11
    public static let closing: Float = 0.55
    /// How far the camera leans in a bend, in radians for each unit of bend.
    public static let lean: Float = 40

    /// The camera at a speed: the view widens and the camera moves in.
    public func at(speed: Double) -> RideCamera {
        let rush = RideCamera.rush(speed: speed)
        var camera = self
        camera.fieldOfView += RideCamera.widening * rush
        camera.back -= RideCamera.closing * rush
        return camera
    }

    /// The camera part of the way to another, for gliding between views.
    public func towards(_ other: RideCamera, by share: Float) -> RideCamera {
        func mix(_ a: Float, _ b: Float) -> Float { a + (b - a) * share }
        return RideCamera(
            other.name, right: mix(right, other.right), up: mix(up, other.up), back: mix(back, other.back),
            lookLeft: mix(lookLeft, other.lookLeft), lookUp: mix(lookUp, other.lookUp),
            lookAhead: mix(lookAhead, other.lookAhead), fieldOfView: mix(fieldOfView, other.fieldOfView))
    }
}
