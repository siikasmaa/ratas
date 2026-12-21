// The world in motion: how far the rider has come, where the legs and wheels are, where the camera
// is and where the arch stands, from one picture to the next. It is the canvas's own frame loop,
// kept apart from any renderer. See "How the world looks" in docs/cycling-app.md.

import Foundation

/// What the world needs to know of a ride, whatever kind of ride it is.
public struct WorldRide: Equatable, Sendable {
    /// In km/h and in turns of the pedals a minute. Both are 0 in a ride that is paused.
    public var speed: Double
    public var cadence: Double
    /// The zone the kerb is coloured by.
    public var zone: PowerZone
    /// The zone the next arch leads to, when there is a step after this one.
    public var nextZone: PowerZone?
    /// How far ahead the arch to the next step should stand, in metres, once this step is nearly over.
    public var archAhead: Double?
    /// Which step of the ride this is. An arch is stood once for each.
    public var step: Int?

    public init(
        speed: Double, cadence: Double, zone: PowerZone, nextZone: PowerZone? = nil, archAhead: Double? = nil,
        step: Int? = nil
    ) {
        self.speed = speed
        self.cadence = cadence
        self.zone = zone
        self.nextZone = nextZone
        self.archAhead = archAhead
        self.step = step
    }

    /// A workout ride, or a ride with no steps.
    public init(_ ride: RideState) {
        self.init(
            speed: ride.paused ? 0 : ride.speed, cadence: ride.paused ? 0 : Double(ride.cadence), zone: ride.zone,
            nextZone: ride.nextZone, archAhead: ride.archAhead, step: ride.place?.index)
    }
}

public struct WorldMotion: Sendable {
    /// The longest step taken at once, in seconds. A longer wait between pictures is cut to this.
    public static let longestStep = 0.05

    /// Seconds of motion so far.
    public private(set) var time = 0.0
    /// The speed that is drawn, in km/h, which follows the speed that is ridden.
    public private(set) var speed: Double
    /// How far along the loop of the world the rider is, in metres.
    public private(set) var distance: Double
    public private(set) var pedalAngle = RiderMotion.startingPedalAngle
    public private(set) var wheelAngle = RiderMotion.startingWheelAngle
    /// The camera, on its way to the view that was last asked for.
    public private(set) var camera: RideCamera
    /// Where along the loop the arch stands, and the zone it leads to.
    public private(set) var arch: Double?
    public private(set) var archZone: PowerZone?
    /// The step of the workout the arch ends.
    private var archStep: Int?

    public init(speed: Double = 0, camera: RideCamera, start: Double = World.rideStart) {
        self.speed = speed
        self.camera = camera
        distance = start
    }

    /// Moves everything on.
    ///
    /// - Parameters:
    ///   - seconds: Since the last picture.
    ///   - ridden: The speed in km/h.
    ///   - cadence: In turns of the pedals a minute.
    ///   - wanted: The view the camera is to glide to.
    public mutating func advance(by seconds: Double, speed ridden: Double, cadence: Double, camera wanted: RideCamera) {
        let seconds = min(WorldMotion.longestStep, max(0, seconds))
        speed = RiderMotion.drawnSpeed(speed, towards: ridden, after: seconds)
        distance += speed / 3.6 * seconds
        time += seconds
        pedalAngle += RiderMotion.pedalRate(cadence: cadence, speed: speed) * seconds
        wheelAngle += RiderMotion.wheelRate(speed: speed) * seconds
        camera = camera.towards(wanted, by: seconds > 0 ? Float(min(1, seconds * 3)) : 1)
    }

    /// Moves everything on by a ride. A paused ride slows to a stop.
    public mutating func advance(by seconds: Double, ride: WorldRide, camera wanted: RideCamera) {
        follow(ride)
        advance(by: seconds, speed: ride.speed, cadence: ride.cadence, camera: wanted)
    }

    public mutating func advance(by seconds: Double, ride: RideState, camera wanted: RideCamera) {
        advance(by: seconds, ride: WorldRide(ride), camera: wanted)
    }

    public mutating func follow(_ ride: RideState) {
        follow(WorldRide(ride))
    }

    /// Stands the arch on the road when a step of the workout is nearly over, once for each step
    /// and only when no arch is in sight, and takes it away when the step after has begun and the
    /// arch is out of sight. While it stands it leads to whatever the ride says comes next.
    public mutating func follow(_ ride: WorldRide) {
        let step = ride.step
        if let ahead = ride.archAhead, let step, let next = ride.nextZone, archStep != step, archZ == nil {
            arch = distance + ahead
            archZone = next
            archStep = step
        } else if arch != nil {
            if step == archStep {
                // The step it ends is still being ridden: a change of intensity changes what it leads to.
                archZone = ride.nextZone ?? archZone
            } else if archZ == nil {
                arch = nil
                archZone = nil
                archStep = nil
            } else {
                // The next step has begun before the arch is passed: it leads to the zone the ride is now in.
                archZone = ride.zone
            }
        }
    }

    // MARK: Where things are

    /// Where along z a chunk of the land goes.
    public func chunkZ(_ chunk: Int) -> Float {
        World.chunkZ(chunk, distance: distance)
    }

    /// Where along z the arch stands, whether or not it is in sight.
    public var archPlace: Float? {
        arch.map { WorldArch.z(at: $0, distance: distance) }
    }

    /// Where along z the arch is drawn, when it is in sight.
    public var archZ: Float? {
        archPlace.flatMap { WorldArch.isSeen(z: $0) ? $0 : nil }
    }

    /// Where along z a pair of the kerb's blocks is, and whether it already shows the zone to come.
    ///
    /// - Parameters:
    ///   - pair: Which pair beside the chunk, from the chunk's start.
    public func kerbPair(_ pair: Int, chunk: Int) -> (z: Float, next: Bool) {
        let z = chunkZ(chunk) + WorldKerbs.pairZ(pair)
        return (z, WorldKerbs.showsNextZone(z: z, arch: archPlace))
    }

    // MARK: The sun on what moves

    /// How much of the sun reaches something on the road, and the road where its shadow falls,
    /// both from 0 to 1. Under a tree a rider is darker and throws no shadow.
    ///
    /// - Parameters:
    ///   - position: Where it is, as it is drawn: the rider is at z = 0.
    ///   - towards: Towards the sun.
    public func sun(at position: SIMD3<Float>, from road: WorldRoadSun, towards: SIMD3<Float>) -> (rider: Float, shadow: Float) {
        func along(_ z: Float) -> Double { distance - Double(z) }
        // A bike is about this long either way from its middle.
        var rider: Float = 0
        for ahead: Float in [-0.6, 0, 0.6] {
            rider += road.onRider(x: position.x, along: along(position.z + ahead)) / 3
        }
        // The middle of the shadow is where the rider's middle falls on the road.
        let thrown = towards.y > 0 ? -WorldRoadSun.riderHeight / towards.y : 0
        let shadow = road.onRoad(x: position.x + towards.x * thrown, along: along(position.z + towards.z * thrown))
        return (rider, shadow)
    }

    /// How far sideways the clouds have drifted.
    public var cloudDrift: Float {
        World.cloudDrift(time: time)
    }

    /// Where every part of the rider is.
    public func rider(_ pose: RiderPose) -> [RiderPartName: RiderPlacement] {
        RiderMotion.placements(pose: pose, pedalAngle: pedalAngle, wheelAngle: wheelAngle)
    }

    /// Where a pacer is on the road, and where every part of it is. The first pacer is number 1.
    public func pacer(_ pacer: RiderPacer, number: Int, beside pose: RiderPose) -> (position: SIMD3<Float>, parts: [RiderPartName: RiderPlacement]) {
        let parts = RiderMotion.placements(
            pose: RiderPacer.pose(beside: pose), pedalAngle: RiderPacer.pedalAngle(beside: pedalAngle, number: number),
            wheelAngle: wheelAngle, sway: RiderPacer.sway(beside: pose))
        return (pacer.position(time: time, number: number), parts)
    }

    // MARK: The camera

    /// The camera as speed has it: the view wider and the camera nearer.
    public var view: RideCamera {
        camera.at(speed: speed)
    }

    /// Where the camera is, with the shake of speed in it.
    public var eye: SIMD3<Float> {
        let shake = Double(RideCamera.rush(speed: speed)) * 0.012
        return view.position + SIMD3(Float(sin(time * 23) * shake), Float(sin(time * 31) * shake), 0)
    }

    /// The point the camera looks at.
    public var target: SIMD3<Float> {
        view.target
    }
}
