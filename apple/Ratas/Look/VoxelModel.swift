import CoreGraphics
import Foundation
import RatasKit
import RealityKit

// The package's pieces of a world as RealityKit's meshes and materials.
//
// RealityKit's stock materials do not take a colour for each corner of a mesh, and the canvas's look
// needs one: darker where cubes meet, a shade of its own for every cube. So each piece comes with a
// small picture of every colour its faces can have, already lit and through the tone curve
// (RatasKit's VoxelSwatches), and each corner points into it. The material only shows the picture,
// and takes no light of RealityKit's. Whether RealityKit can do more than this, its own light,
// shadows and fog, is an open question in docs/cycling-app.md.

enum VoxelModelError: Error {
    case picture
}

@MainActor
enum VoxelModel {
    /// A picture of colours as a texture. It is not compressed and has no smaller copies, so that
    /// neighbouring colours never mix.
    ///
    /// - Parameter pixels: Red, green, blue and a byte that is not read, in sRGB, the top row first.
    static func texture(pixels: [UInt8], width: Int, height: Int) throws -> TextureResource {
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(
                  width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                  space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { throw VoxelModelError.picture }
        return try TextureResource(image: image, options: .init(semantic: .color, compression: .none, mipmapsMode: .none))
    }

    /// A material that shows a picture as it is: the light is already in it.
    static func material(_ texture: TextureResource, opacity: Float = 1) -> UnlitMaterial {
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color = .init(tint: .white, texture: .init(texture))
        if opacity < 1 {
            material.blending = .transparent(opacity: .init(scale: opacity))
        }
        return material
    }

    /// The material for a piece's own picture.
    static func material(_ piece: WorldPiece) throws -> UnlitMaterial {
        let swatches = piece.swatches
        return material(
            try texture(pixels: swatches.pixels, width: swatches.width, height: swatches.height),
            opacity: piece.opacity)
    }

    /// A mesh whose corners each point into a picture.
    static func mesh(
        positions: [SIMD3<Float>], normals: [SIMD3<Float>]? = nil, places: [SIMD2<Float>], indices: [UInt32]
    ) throws -> MeshResource {
        var descriptor = MeshDescriptor(name: "voxels")
        descriptor.positions = MeshBuffers.Positions(positions)
        if let normals {
            descriptor.normals = MeshBuffers.Normals(normals)
        }
        descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(places)
        descriptor.primitives = .triangles(indices)
        return try MeshResource.generate(from: [descriptor])
    }

    static func mesh(_ piece: WorldPiece) throws -> MeshResource {
        try mesh(
            positions: piece.mesh.positions, normals: piece.mesh.normals, places: piece.places,
            indices: piece.mesh.indices)
    }

    /// An entity for a piece. Nil for a piece with nothing in it, or one that could not be made.
    ///
    /// - Parameter material: The material of the piece's picture, where several pieces share one.
    static func entity(_ piece: WorldPiece, material: UnlitMaterial? = nil) -> ModelEntity? {
        guard !piece.mesh.indices.isEmpty, let mesh = try? mesh(piece),
              let material = try? material ?? self.material(piece)
        else { return nil }
        return ModelEntity(mesh: mesh, materials: [material])
    }
}
