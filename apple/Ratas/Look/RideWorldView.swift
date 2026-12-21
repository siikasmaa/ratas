import RatasKit
import RealityKit
import SwiftUI
import simd

// The world behind the panels: the land, the mountains, the clouds, the water, the kerb, the arch
// and the rider, drawn by RealityKit from the pieces RatasKit hands out and moved by its WorldMotion.
// See "The look" in docs/cycling-app.md.
//
// This is the first slice. The road is straight, and there are no shadows, no fog, no blur, no
// shine of the sun off a surface and no sun in the sky: the pieces carry their own light and
// RealityKit adds none. It has not been built.

struct RideWorldView: View {
    let ride: WorldRide
    let camera: RideCamera
    var theme = WorldTheme.lake
    var pose = RiderPose.seated
    /// How far along the loop of the world the ride begins.
    var start = World.rideStart
    /// Whether the threshold artboard's pacer rides ahead on the left.
    var pacer = false

    @State private var stage = WorldStage()

    var body: some View {
        RealityView { content in
            #if os(iOS)
            content.camera = .virtual
            #endif
            content.add(stage.root)
            stage.updates = content.subscribe(to: SceneEvents.Update.self) { [weak stage] event in
                stage?.advance(by: event.deltaTime)
            }
            let world = World(theme: theme)
            stage.begin(world, ride: ride, camera: camera, pose: pose, start: start, pacer: pacer)
            // The view is shown once this returns, so the land is made after it, and comes in a chunk at a time.
            Task { await stage.buildLand(world) }
        } update: { _ in
            stage.ride = ride
            stage.wanted = camera
        }
    }
}

/// Everything RealityKit draws of a world, and the motion that places it for each picture.
@MainActor
final class WorldStage {
    let root = Entity()
    /// The ride as it is now, and the view the camera is to glide to.
    var ride: WorldRide?
    var wanted = RideCamera.appleTV
    /// Kept so that the pictures keep coming.
    var updates: EventSubscription?

    private var motion: WorldMotion?
    private var building = false
    private var pose = RiderPose.seated
    private let eye = PerspectiveCamera()
    private var sky: Entity?
    private var clouds: Entity?
    private var chunks: [Int: Entity] = [:]
    private var cream: Entity?
    private var pairs: [ModelEntity] = []
    private var pairShows: [PowerZone?] = []
    private var kerbMaterials: [PowerZone: UnlitMaterial] = [:]
    private var arch: ModelEntity?
    private var archMaterials: [PowerZone: UnlitMaterial] = [:]
    private var archShows: PowerZone?
    private var rider: [RiderPartName: Entity] = [:]
    private var pacer: (whole: Entity, parts: [RiderPartName: Entity])?

    /// Makes what is quick to make: the camera, the sky, the kerb and the riders.
    func begin(_ world: World, ride: WorldRide, camera: RideCamera, pose: RiderPose, start: Double, pacer rides: Bool) {
        guard motion == nil else { return }
        self.ride = ride
        self.pose = pose
        wanted = camera
        let light = world.look.light
        let motion = WorldMotion(speed: ride.speed, camera: camera, start: start)
        self.motion = motion

        eye.camera.near = 0.3
        eye.camera.far = 1400
        eye.camera.fieldOfViewOrientation = .vertical
        root.addChild(eye)

        addSky(world.look)
        rider = addRider(RiderModel(kit: .rider, pose: pose), light: light, to: root)
        if rides {
            let whole = Entity()
            root.addChild(whole)
            let model = RiderModel(kit: RiderPacer.threshold.kit, pose: RiderPacer.pose(beside: pose))
            pacer = (whole, addRider(model, light: light, to: whole))
        }
        addKerb(light)
        place(motion, zone: ride.zone)
    }

    /// Makes the water, the mountains and the clouds, and then the land, the nearest chunk first.
    /// The cubes are worked out away from the screen.
    func buildLand(_ world: World) async {
        guard let motion, !building else { return }
        building = true

        let far = await Task.detached { (world.waterPiece(), world.mountainPiece(), world.cloudPiece()) }.value
        for piece in [far.0, far.1] {
            if let entity = VoxelModel.entity(piece) { root.addChild(entity) }
        }
        if let entity = VoxelModel.entity(far.2) {
            root.addChild(entity)
            clouds = entity
        }

        let swatches = world.landSwatches
        let land = try? VoxelModel.material(
            VoxelModel.texture(pixels: swatches.pixels, width: swatches.width, height: swatches.height))
        // A chunk lies from where it is put to 48 m further on, so its middle is 24 m beyond that.
        let order = (0..<World.chunkCount).sorted { abs(motion.chunkZ($0) - 24) < abs(motion.chunkZ($1) - 24) }
        for chunk in order {
            let pieces = await Task.detached { world.land(chunk: chunk, swatches: swatches) }.value
            let whole = Entity()
            for piece in pieces {
                if let strip = VoxelModel.entity(piece, material: land) { whole.addChild(strip) }
            }
            whole.position.z = (self.motion ?? motion).chunkZ(chunk)
            root.addChild(whole)
            chunks[chunk] = whole
        }
    }

    /// Moves the world on, for the next picture.
    func advance(by seconds: TimeInterval) {
        guard var motion, let ride else { return }
        motion.advance(by: seconds, ride: ride, camera: wanted)
        self.motion = motion
        place(motion, zone: ride.zone)
    }

    // MARK: Making

    private func addSky(_ look: WorldLook) {
        let dome = WorldSky(look: look)
        guard let texture = try? VoxelModel.texture(pixels: dome.pixels, width: dome.width, height: dome.height),
              let mesh = try? VoxelModel.mesh(
                  positions: dome.positions.map { $0 * WorldSky.radius }, places: dome.places, indices: dome.indices)
        else { return }
        let entity = ModelEntity(mesh: mesh, materials: [VoxelModel.material(texture)])
        root.addChild(entity)
        sky = entity
    }

    /// An entity for each part of a rider, each holding what is drawn of it.
    private func addRider(_ model: RiderModel, light: WorldLight, to whole: Entity) -> [RiderPartName: Entity] {
        var parts: [RiderPartName: Entity] = [:]
        let pieces = model.pieces(light: light)
        for name in RiderPartName.allCases {
            let part = Entity()
            for piece in pieces[name] ?? [] {
                if let drawn = VoxelModel.entity(piece) { part.addChild(drawn) }
            }
            whole.addChild(part)
            parts[name] = part
        }
        return parts
    }

    private func addKerb(_ light: WorldLight) {
        if let entity = VoxelModel.entity(WorldKerbs.creamPiece(light: light)) {
            root.addChild(entity)
            cream = entity
        }
        // A material for each zone, for the pairs of blocks and for the arch to change between.
        for zone in PowerZone.allCases {
            kerbMaterials[zone] = try? VoxelModel.material(WorldKerbs.zonePiece(zone: zone.worldColor, light: light))
            archMaterials[zone] = try? VoxelModel.material(WorldArch.piece(zone: zone.worldColor, light: light))
        }
        let pair = WorldKerbs.zonePiece(zone: PowerZone.one.worldColor, light: light)
        if let mesh = try? VoxelModel.mesh(pair) {
            for _ in 0..<WorldKerbs.zonePairs {
                let entity = ModelEntity(mesh: mesh, materials: [])
                root.addChild(entity)
                pairs.append(entity)
            }
            pairShows = Array(repeating: nil, count: pairs.count)
        }
        if let mesh = try? VoxelModel.mesh(WorldArch.piece(zone: PowerZone.one.worldColor, light: light)) {
            let entity = ModelEntity(mesh: mesh, materials: [])
            entity.isEnabled = false
            root.addChild(entity)
            arch = entity
        }
    }

    // MARK: Placing

    private func place(_ motion: WorldMotion, zone: PowerZone) {
        let position = motion.eye
        let forward = simd_normalize(motion.target - position)
        let right = simd_normalize(simd_cross(forward, SIMD3<Float>(0, 1, 0)))
        let up = simd_cross(right, forward)
        // A camera looks down its own -z.
        eye.transform = Transform(matrix: simd_float4x4(columns: (
            SIMD4(right, 0), SIMD4(up, 0), SIMD4(-forward, 0), SIMD4(position, 1))))
        eye.camera.fieldOfViewInDegrees = motion.view.fieldOfView
        sky?.position = position
        clouds?.position.x = motion.cloudDrift

        for (chunk, entity) in chunks {
            entity.position.z = motion.chunkZ(chunk)
        }
        cream?.position.z = motion.kerbOffset
        let next = motion.archZone ?? zone
        for index in pairs.indices {
            let pair = motion.zonePair(index)
            pairs[index].position.z = pair.z
            let shows = pair.next ? next : zone
            if pairShows[index] != shows, let material = kerbMaterials[shows] {
                pairs[index].model?.materials = [material]
                pairShows[index] = shows
            }
        }
        if let arch {
            if let z = motion.archZ, let leads = motion.archZone {
                arch.position.z = z
                if archShows != leads, let material = archMaterials[leads] {
                    arch.model?.materials = [material]
                    archShows = leads
                }
                arch.isEnabled = true
            } else {
                arch.isEnabled = false
            }
        }

        put(motion.rider(pose), on: rider)
        if let pacer {
            let rides = motion.pacer(.threshold, number: 1, beside: pose)
            pacer.whole.position = rides.position
            put(rides.parts, on: pacer.parts)
        }
    }

    private func put(_ placements: [RiderPartName: RiderPlacement], on parts: [RiderPartName: Entity]) {
        for (name, placement) in placements {
            parts[name]?.transform = Transform(matrix: simd_float4x4(columns: (
                SIMD4(placement.x, 0), SIMD4(placement.y, 0), SIMD4(placement.z, 0), SIMD4(placement.position, 1))))
        }
    }
}
