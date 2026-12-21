import Metal
import RatasKit
import RealityKit
import Synchronization
import simd

// The blur of speed, as a pass over the picture RealityKit has drawn. See "The look" in
// docs/cycling-app.md.
//
// The canvas smears each point of the world along the way the point went while a shutter was open,
// and draws the riders sharp over that. RealityKit draws the riders and the world into one picture,
// so here the smear leaves out what is in the room a rider takes on the road: such a point is shown
// as it is, and is not smeared into the points around it. The sky is left out too, by how far off
// it is. How far a point goes comes from how far away it is, which RealityKit hands over with the picture. The numbers are RatasKit's WorldBlur,
// and the arithmetic is in WorldBlur.metal. It has not been built.

/// What the blur needs to know of a picture.
struct WorldBlurView: Sendable {
    /// Where the camera is in the world and how it is turned.
    var camera = matrix_identity_float4x4
    /// How far the world went while the shutter was open, as the camera sees it. Nothing when
    /// nothing is to be smeared.
    var travel = SIMD3<Float>()
    /// Where the riders are on the road: the rider, and the pacer when there is one.
    var riders: [SIMD3<Float>] = []
}

/// The same as the kernel reads it. It has to match `BlurNumbers` in WorldBlur.metal field for field.
private struct BlurNumbers {
    /// From what the camera sees to the picture, and back.
    var projection: simd_float4x4
    var unprojection: simd_float4x4
    var camera: simd_float4x4
    var travel: SIMD4<Float>
    /// Where each rider is, and 1 when there is one.
    var rider: SIMD4<Float>
    var pacer: SIMD4<Float>
    /// The room a rider takes: to either side, from this height, to this height, ahead and behind.
    var room: SIMD4<Float>
    /// Where the rear and the front wheel are along the road, and how far to either side and
    /// ahead and behind each the foot of a tyre is.
    var tyres: SIMD4<Float>
    var longest: Float
    var nearest: Float
    var vignette: Float
    var farthest: Float
    var samples: Int32
}

final class WorldBlurEffect: PostProcessEffect {
    /// Metal's pipelines can be used from any thread.
    private struct Pipeline: @unchecked Sendable {
        let state: any MTLComputePipelineState
    }

    private struct State: Sendable {
        var pipeline: Pipeline?
        var view = WorldBlurView()
    }

    /// RealityKit does not say which thread it draws on, so what both sides touch is behind a lock.
    private let state = Mutex(State())

    /// Tells the blur about the picture that is drawn next.
    func show(_ view: WorldBlurView) {
        state.withLock { $0.view = view }
    }

    /// RealityKit calls this once, before the first picture.
    func prepare(for device: any MTLDevice) {
        guard state.withLock({ $0.pipeline == nil }) else { return }
        guard let library = device.makeDefaultLibrary(), let kernel = library.makeFunction(name: "worldBlur"),
              let made = try? device.makeComputePipelineState(function: kernel)
        else { return }
        state.withLock { $0.pipeline = Pipeline(state: made) }
    }

    /// RealityKit calls this for every picture. Something has to be written, or nothing is shown.
    func postProcess(context: borrowing PostProcessEffectContext<any MTLCommandBuffer>) {
        let (made, view) = state.withLock { ($0.pipeline, $0.view) }
        // The kernel reads the distances as a plain picture of them, one to a pixel.
        guard let pipeline = made?.state, context.sourceDepthTexture.textureType == .type2D,
              let encoder = context.commandBuffer.makeComputeCommandEncoder()
        else {
            // Without the kernel, or with distances it cannot read, the picture is passed on as it is.
            let copy = context.commandBuffer.makeBlitCommandEncoder()
            copy?.copy(from: context.sourceColorTexture, to: context.targetColorTexture)
            copy?.endEncoding()
            return
        }

        // The oldest chips cannot write the picture's kind of pixel from a kernel, and take a plain view of it.
        let target: any MTLTexture
        if context.device.supportsFamily(.apple2) {
            target = context.targetColorTexture
        } else {
            target = context.targetColorTexture.makeTextureView(pixelFormat: .bgra8Unorm) ?? context.targetColorTexture
        }

        func place(_ rider: Int) -> SIMD4<Float> {
            view.riders.indices.contains(rider) ? SIMD4(view.riders[rider], 1) : SIMD4()
        }
        let room = WorldBlur.riderRoom
        let tyres = WorldBlur.tyreRoom
        let projection = context.projection
        var numbers = BlurNumbers(
            projection: projection, unprojection: projection.inverse, camera: view.camera,
            travel: SIMD4(view.travel, 0), rider: place(0), pacer: place(1),
            room: SIMD4(room.side, room.low, room.high, room.along),
            tyres: SIMD4(WorldBlur.wheels.rear, WorldBlur.wheels.front, tyres.side, tyres.along),
            longest: WorldBlur.longest, nearest: WorldBlur.nearest, vignette: WorldBlur.vignette,
            farthest: WorldBlur.farthest, samples: Int32(WorldBlur.samples))

        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(context.sourceColorTexture, index: 0)
        encoder.setTexture(context.sourceDepthTexture, index: 1)
        encoder.setTexture(target, index: 2)
        encoder.setBytes(&numbers, length: MemoryLayout<BlurNumbers>.stride, index: 0)

        let wide = pipeline.threadExecutionWidth
        let high = max(1, pipeline.maxTotalThreadsPerThreadgroup / wide)
        let group = MTLSize(width: wide, height: high, depth: 1)
        if context.device.supportsFamily(.apple4) {
            encoder.dispatchThreads(MTLSize(width: target.width, height: target.height, depth: 1), threadsPerThreadgroup: group)
        } else {
            // Older chips take whole groups only. The kernel leaves out what falls beyond the picture.
            encoder.dispatchThreadgroups(
                MTLSize(width: (target.width + wide - 1) / wide, height: (target.height + high - 1) / high, depth: 1),
                threadsPerThreadgroup: group)
        }
        encoder.endEncoding()
        // The buffer of commands is RealityKit's to send.
    }
}
