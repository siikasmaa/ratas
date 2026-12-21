import RatasKit
import RealityKit
import SwiftUI
import simd

// The world behind the panels: the land, the mountains, the clouds, the water, the kerb, the arch
// and the rider, drawn by RealityKit from the pieces RatasKit hands out and moved by its WorldMotion.
// See "The look" in docs/cycling-app.md.
//
// The pieces carry their own light and RealityKit adds none. The shadows of the land are in the
// pieces' pictures (RatasKit's WorldLand works them out once), and the riders and the arch lay
// theirs on the road as flat dark shapes. The blur of speed is a pass over the finished picture
// (WorldBlurEffect). The road is straight, and there is no fog, no shine of the sun off a surface
// and no sun in the sky. It has not been built.

struct RideWorldView: View {
    let ride: WorldRide
    let camera: RideCamera
    var theme = WorldTheme.lake
    var pose = RiderPose.seated
    /// How far along the loop of the world the ride begins.
    var start = World.rideStart
    /// Whether the threshold artboard's pacer rides ahead on the left.
    var pacer = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage = WorldStage()

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            // RealityKit's own blur would smear the riders too, and smear what is already smeared.
            content.renderingEffects.motionBlur = .disabled
            content.renderingEffects.customPostProcessing = .effect(stage.blur)
            content.add(stage.root)
            stage.updates = content.subscribe(to: SceneEvents.Update.self) { [weak stage] event in
                stage?.advance(by: event.deltaTime)
            }
            let world = World(theme: theme)
            stage.blurs = !reduceMotion
            stage.begin(world, ride: ride, camera: camera, pose: pose, start: start, pacer: pacer)
            // The view is shown once this returns, so the land is made after it, and comes in a chunk at a time.
            Task { await stage.buildLand(world) }
        } update: { _ in
            stage.ride = ride
            stage.wanted = camera
            stage.blurs = !reduceMotion
        }
    }
}

/// Everything RealityKit draws of a world, and the motion that places it for each picture.
@MainActor
final class WorldStage {
    let root = Entity()
    /// The pass that smears the finished picture by speed.
    let blur = WorldBlurEffect()
    /// The ride as it is now, and the view the camera is to glide to.
    var ride: WorldRide?
    var wanted = RideCamera.appleTV
    /// Whether speed smears the picture. The corners are darker either way.
    var blurs = true
    /// Kept so that the pictures keep coming.
    var updates: EventSubscription?

    /// A rider as it is drawn: its parts, its colours for every amount of sun, and its shadow.
    private struct Staged {
        let model: RiderModel
        /// Where the rider is on the road.
        let whole: Entity
        var parts: [RiderPartName: Entity] = [:]
        /// What is drawn of it: which piece of which part, the picture and the material it has in
        /// the open sun, and once they are made its materials for every amount of sun, the open
        /// sun last.
        var drawn: [Drawn] = []
        /// Which of those materials are shown.
        var shows = RiderModel.sunSteps
        /// The rider laid flat on the road: the move, the last turn and the stretch.
        let shadow: Entity
        var shadowParts: [RiderPartName: Entity] = [:]
    }

    private struct Drawn {
        let name: RiderPartName
        let index: Int
        let entity: ModelEntity
        let picture: WorldPicture
        let open: UnlitMaterial
        var sun: [UnlitMaterial] = []
    }

    /// A pair of the kerb's blocks that changes colour with the zone.
    private struct KerbPair {
        let chunk: Int
        /// Which pair beside its chunk, from the chunk's start.
        let pair: Int
        let entity: ModelEntity
        var shows: PowerZone?
    }

    /// How far above the road the shadows lie, in metres, so that the road does not show through
    /// them in stripes: the arch's first, the riders' over it.
    private static let archShadowLift: Float = 0.005
    private static let riderShadowLift: Float = 0.01

    private var world: World?
    private var motion: WorldMotion?
    private var building = false
    private var pose = RiderPose.seated
    private let eye = PerspectiveCamera()
    private var sky: Entity?
    private var clouds: Entity?
    private var chunks: [Int: Entity] = [:]
    private var pairs: [KerbPair] = []
    private var kerbMaterials: [PowerZone: UnlitMaterial] = [:]
    private var arch: ModelEntity?
    private var archMaterials: [PowerZone: UnlitMaterial] = [:]
    private var archShows: PowerZone?
    private var archShadow: ModelEntity?
    /// Where along the loop the arch stood when its shadow was made.
    private var archShadowAt: Double?
    private var rider: Staged?
    private var pacer: Staged?
    /// All the land at once, which says where the sun reaches, and what it says of the road.
    private var land: WorldLand?
    private var roadSun: WorldRoadSun?
    private var shadowMaterial = VoxelModel.shadow(opacity: 0)
    /// The shadows laid on the road are drawn as one thing, so that where two parts of a shadow,
    /// or a rider's shadow and the arch's, lie over each other the road is darkened once.
    private let shadowGroup = ModelSortGroup(depthPass: .prePass)

    /// Makes what is quick to make: the camera, the sky, the arch and the riders.
    func begin(_ world: World, ride: WorldRide, camera: RideCamera, pose: RiderPose, start: Double, pacer rides: Bool) {
        guard motion == nil else { return }
        self.world = world
        self.ride = ride
        self.pose = pose
        wanted = camera
        let light = world.look.light
        let motion = WorldMotion(speed: ride.speed, camera: camera, start: start)
        self.motion = motion
        shadowMaterial = VoxelModel.shadow(opacity: world.shadowOpacity)

        eye.camera.near = 0.3
        eye.camera.far = 1400
        eye.camera.fieldOfViewOrientation = .vertical
        root.addChild(eye)

        addSky(world.look)
        rider = addRider(RiderModel(kit: .rider, pose: pose), light: light)
        if rides {
            pacer = addRider(RiderModel(kit: RiderPacer.threshold.kit, pose: RiderPacer.pose(beside: pose)), light: light)
        }
        addArch(light)
        place(motion, zone: ride.zone)
    }

    /// Makes the water, the mountains and the clouds, and then the land with its shadows and its
    /// kerb, the nearest chunk first. The cubes and the shadows are worked out away from the screen.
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

        let land = await Task.detached { WorldLand(world) }.value
        self.land = land
        let light = world.look.light

        // The riders' colours for every amount of sun but the open sun, which they are made in.
        let models = [rider?.model, pacer?.model]
        let dimmer = await Task.detached {
            models.map { model in
                model.map { model in
                    (0..<RiderModel.sunSteps).map {
                        model.pictures(light: light, sunlight: Float($0) / Float(RiderModel.sunSteps))
                    }
                }
            }
        }.value
        if var staged = rider, let levels = dimmer[0] {
            addSunLevels(levels, to: &staged)
            rider = staged
        }
        if var staged = pacer, let levels = dimmer[1] {
            addSunLevels(levels, to: &staged)
            pacer = staged
        }
        // Once this is known the riders are lit by where they are, so it comes after their colours.
        roadSun = await Task.detached { land.roadSun() }.value

        let swatches = world.landSwatches
        let shared = try? VoxelModel.material(swatches.picture)
        let creamSwatches = WorldKerbs.creamSwatches(light: light)
        let cream = try? VoxelModel.material(creamSwatches.picture)
        // A material for each zone, for the pairs of blocks to change between. Every zone's
        // picture is laid out the same, so a pair's corners read any of them.
        var zoneSwatches: VoxelSwatches?
        for zone in PowerZone.allCases {
            let colours = WorldKerbs.zoneSwatches(zone: zone.worldColor, light: light)
            kerbMaterials[zone] = try? VoxelModel.material(colours.picture)
            zoneSwatches = zoneSwatches ?? colours
        }

        // A chunk lies from where it is put to 48 m further on, so its middle is 24 m beyond that.
        let order = (0..<World.chunkCount).sorted { abs(motion.chunkZ($0) - 24) < abs(motion.chunkZ($1) - 24) }
        for chunk in order {
            let made = await Task.detached { (land.pieces(chunk: chunk, swatches: swatches), land.kerbs(chunk: chunk)) }.value
            let whole = Entity()
            for (index, piece) in made.0.enumerated() {
                // The first is the ground, which has a picture of its own. The rest read the land's.
                if let strip = VoxelModel.entity(piece, material: index == 0 ? nil : shared) { whole.addChild(strip) }
            }
            if let blocks = VoxelModel.entity(WorldPiece(made.1.cream, creamSwatches), material: cream) {
                whole.addChild(blocks)
            }
            for (index, blocks) in made.1.zone.enumerated() {
                guard let zoneSwatches, let mesh = try? VoxelModel.mesh(WorldPiece(blocks, zoneSwatches)) else { continue }
                let entity = ModelEntity(mesh: mesh, materials: [])
                whole.addChild(entity)
                // Every other pair is in the zone's colour, from the first.
                pairs.append(KerbPair(chunk: chunk, pair: index * 2, entity: entity))
            }
            let now = self.motion ?? motion
            whole.position.z = now.chunkZ(chunk)
            root.addChild(whole)
            chunks[chunk] = whole
            colourKerb(now, zone: ride?.zone ?? .one)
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

    /// A rider: an entity for each part holding what is drawn of it, and the same parts again in
    /// black, laid flat on the road as its shadow.
    private func addRider(_ model: RiderModel, light: WorldLight) -> Staged {
        // What lays a thing down along the sun's rays: a turn, a stretch and a turn.
        let flat = ShadowFlattening(sun: light.sunDirection)
        let shadow = Entity()
        shadow.transform = VoxelModel.transform(flat.outer)
        shadow.scale = flat.scale
        shadow.components.set(OpacityComponent(opacity: 0))
        shadow.isEnabled = false
        let lying = Entity()
        lying.transform = VoxelModel.transform(flat.inner)
        shadow.addChild(lying)

        var staged = Staged(model: model, whole: Entity(), shadow: shadow)
        // Pieces that read the same picture share its material.
        var materials: [WorldPicture: UnlitMaterial] = [:]
        let pieces = model.pieces(light: light)
        for name in RiderPartName.allCases {
            let part = Entity()
            let fallen = Entity()
            for (index, piece) in (pieces[name] ?? []).enumerated() {
                guard !piece.mesh.indices.isEmpty, let mesh = try? VoxelModel.mesh(piece) else { continue }
                let opaque = piece.opacity >= 1
                guard let open = (opaque ? materials[piece.picture] : nil) ?? (try? VoxelModel.material(piece))
                else { continue }
                if opaque { materials[piece.picture] = open }
                let drawn = ModelEntity(mesh: mesh, materials: [open])
                part.addChild(drawn)
                staged.drawn.append(Drawn(name: name, index: index, entity: drawn, picture: piece.picture, open: open))
                // What lets the road through throws no shadow.
                if opaque {
                    let dark = ModelEntity(mesh: mesh, materials: [shadowMaterial])
                    dark.components.set(ModelSortGroupComponent(group: shadowGroup, order: 0))
                    fallen.addChild(dark)
                }
            }
            staged.whole.addChild(part)
            staged.parts[name] = part
            lying.addChild(fallen)
            staged.shadowParts[name] = fallen
        }
        root.addChild(staged.whole)
        root.addChild(shadow)
        return staged
    }

    /// Gives a rider its materials for every amount of sun, from pictures made away from the screen.
    ///
    /// - Parameter levels: The rider's pictures from no sun up to just short of the open sun.
    private func addSunLevels(_ levels: [[RiderPartName: [WorldPicture]]], to staged: inout Staged) {
        var materials: [WorldPicture: UnlitMaterial] = [:]
        for at in staged.drawn.indices {
            let piece = staged.drawn[at]
            var sun: [UnlitMaterial] = []
            for level in levels {
                guard let picture = level[piece.name]?[piece.index] else { break }
                // A piece that takes no light has one picture, and keeps its one material.
                guard picture != piece.picture else {
                    sun.append(piece.open)
                    continue
                }
                guard let material = materials[picture] ?? (try? VoxelModel.material(picture)) else { break }
                materials[picture] = material
                sun.append(material)
            }
            if sun.count == levels.count {
                staged.drawn[at].sun = sun + [piece.open]
            }
        }
    }

    private func addArch(_ light: WorldLight) {
        // A material for each zone, for the arch to change between.
        for zone in PowerZone.allCases {
            archMaterials[zone] = try? VoxelModel.material(WorldArch.piece(zone: zone.worldColor, light: light))
        }
        if let mesh = try? VoxelModel.mesh(WorldArch.piece(zone: PowerZone.one.worldColor, light: light)) {
            let entity = ModelEntity(mesh: mesh, materials: [])
            entity.isEnabled = false
            root.addChild(entity)
            arch = entity
        }
    }

    /// Lays the arch's shadow on the road, for where the arch stands now. It moves with the arch.
    private func layArchShadow(at along: Double, by land: WorldLand) {
        archShadow?.removeFromParent()
        archShadow = nil
        archShadowAt = along
        let squares = land.archShadow(at: along)
        guard !squares.indices.isEmpty, let arch,
              let mesh = try? VoxelModel.mesh(
                  positions: squares.positions, places: Array(repeating: .zero, count: squares.positions.count),
                  indices: squares.indices)
        else { return }
        let entity = ModelEntity(mesh: mesh, materials: [shadowMaterial])
        entity.components.set(ModelSortGroupComponent(group: shadowGroup, order: 0))
        entity.position.y = WorldStage.archShadowLift
        arch.addChild(entity)
        archShadow = entity
    }

    // MARK: Placing

    private func place(_ motion: WorldMotion, zone: PowerZone) {
        let position = motion.eye
        let forward = simd_normalize(motion.target - position)
        let right = simd_normalize(simd_cross(forward, SIMD3<Float>(0, 1, 0)))
        let up = simd_cross(right, forward)
        // A camera looks down its own -z.
        let seen = simd_float4x4(columns: (SIMD4(right, 0), SIMD4(up, 0), SIMD4(-forward, 0), SIMD4(position, 1)))
        eye.transform = Transform(matrix: seen)
        eye.camera.fieldOfViewInDegrees = motion.view.fieldOfView
        sky?.position = position
        clouds?.position.x = motion.cloudDrift

        for (chunk, entity) in chunks {
            entity.position.z = motion.chunkZ(chunk)
        }
        colourKerb(motion, zone: zone)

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
        if let stands = motion.arch {
            if archShadowAt != stands, let land { layArchShadow(at: stands, by: land) }
        } else if archShadowAt != nil {
            archShadow?.removeFromParent()
            archShadow = nil
            archShadowAt = nil
        }

        var riders: [SIMD3<Float>] = []
        if var staged = rider {
            put(motion.rider(pose), at: RiderModel.roadPosition, on: &staged, motion: motion)
            rider = staged
            riders.append(RiderModel.roadPosition)
        }
        if var staged = pacer {
            let rides = motion.pacer(.threshold, number: 1, beside: pose)
            put(rides.parts, at: rides.position, on: &staged, motion: motion)
            pacer = staged
            riders.append(rides.position)
        }

        // What the blur needs to know of this picture.
        let travel = blurs
            ? WorldBlur.travel(speed: motion.speed, right: right, up: up, back: -forward) : SIMD3<Float>()
        blur.show(WorldBlurView(camera: seen, travel: travel, riders: riders))
    }

    /// Shows each pair of the kerb's blocks in the zone's colour, or beyond the arch in the colour
    /// of the zone to come.
    private func colourKerb(_ motion: WorldMotion, zone: PowerZone) {
        let next = motion.archZone ?? zone
        for index in pairs.indices {
            let shows = motion.kerbPair(pairs[index].pair, chunk: pairs[index].chunk).next ? next : zone
            if pairs[index].shows != shows, let material = kerbMaterials[shows] {
                pairs[index].entity.model?.materials = [material]
                pairs[index].shows = shows
            }
        }
    }

    /// Puts a rider where it is, in as much sun as reaches it there, with its shadow beside it.
    private func put(
        _ placements: [RiderPartName: RiderPlacement], at position: SIMD3<Float>, on staged: inout Staged,
        motion: WorldMotion
    ) {
        staged.whole.position = position
        for (name, placement) in placements {
            let transform = VoxelModel.transform(placement)
            staged.parts[name]?.transform = transform
            staged.shadowParts[name]?.transform = transform
        }
        staged.shadow.position = position + SIMD3(0, WorldStage.riderShadowLift, 0)

        // Until the land is made nothing is known of the sun: the rider is lit and throws no shadow.
        guard let roadSun, let world else { return }
        let sun = motion.sun(at: position, from: roadSun, towards: world.look.light.sunDirection)
        let step = RiderModel.sunStep(sun.rider)
        if staged.shows != step {
            for piece in staged.drawn where piece.sun.indices.contains(step) {
                piece.entity.model?.materials = [piece.sun[step]]
            }
            staged.shows = step
        }
        // Where the road is already in shadow the rider's shadow is not seen on it.
        staged.shadow.isEnabled = sun.shadow > 0.01
        staged.shadow.components.set(OpacityComponent(opacity: sun.shadow))
    }
}
