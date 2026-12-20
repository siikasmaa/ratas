import Testing
@testable import RatasKit

@Test func theHashIsTheCanvass() {
    // From the canvas's own function, run in Node.
    let cases: [(Int32, Int32, Int32, Double)] = [
        (0, 0, 0, 0),
        (1, 0, 0, 0.5081244609318674),
        (1, 2, 3, 0.9676429512910545),
        (-5, 7, 211, 0.040819456335157156),
        (519, 6, 0, 0.9850517548620701),
        (92, 13, 45, 0.930160345043987),
        (2_147_483_647, -2_147_483_648, 1, 0.1827098880894482),
    ]
    for (a, b, c, expected) in cases {
        #expect(voxelHash(a, b, c) == expected)
    }
}

@Test func coloursAreReadAsWritten() {
    #expect(VoxelColor(0xFFC53D).srgb == SIMD3(1, Float(0xC5) / 255, Float(0x3D) / 255))
    #expect(VoxelColor(0x000000).linear == SIMD3(0, 0, 0))
    #expect(VoxelColor(0xFFFFFF).linear == SIMD3(1, 1, 1))
    // Mid grey in sRGB is about a fifth of the light.
    #expect(abs(VoxelColor(0x808080).linear.x - 0.2159) < 0.0005)
}

private let grey = [VoxelColor(0), VoxelColor(0x808080)]

@Test func aLoneCubeHasFiveFacesAndSixWithItsBottom() {
    var grid = VoxelGrid(nx: 3, ny: 3, nz: 3)
    grid[1, 1, 1] = 1
    let land = voxelMesh(grid, size: 0.5, origin: .zero, palette: grey)
    #expect(land.faces == 5)
    #expect(land.positions.count == 20)
    #expect(!land.normals.contains(SIMD3(0, -1, 0)))
    let whole = voxelMesh(grid, size: 0.5, origin: .zero, palette: grey, bottom: true)
    #expect(whole.faces == 6)
    // Nothing is near it, so every corner is in the open.
    #expect(whole.occlusion.allSatisfy { $0 == 3 })
    // It sits where its cell is.
    #expect(whole.positions.map(\.x).min() == 0.5)
    #expect(whole.positions.map(\.y).max() == 1)
}

@Test func theFaceBetweenTwoCubesIsLeftOut() {
    var grid = VoxelGrid(nx: 4, ny: 3, nz: 3)
    grid[1, 1, 1] = 1
    grid[2, 1, 1] = 1
    #expect(voxelMesh(grid, size: 1, origin: .zero, palette: grey, bottom: true).faces == 10)
}

@Test func theOutermostCellsAreOnlyNeighbours() {
    var grid = VoxelGrid(nx: 3, ny: 2, nz: 3)
    grid[0, 0, 1] = 1
    grid[1, 0, 1] = 1
    // The cube at the edge is not drawn, and it hides the side of the one that is.
    #expect(voxelMesh(grid, size: 1, origin: .zero, palette: grey).faces == 4)
}

@Test func aCornerAgainstAWallIsDarker() {
    // A floor of nine cubes with a post on the middle one.
    var grid = VoxelGrid(nx: 5, ny: 3, nz: 5)
    for x in 1...3 { for z in 1...3 { grid[x, 0, z] = 1 } }
    grid[2, 1, 2] = 1
    let mesh = voxelMesh(grid, size: 1, origin: .zero, palette: grey, jitter: 0)
    // The top of a floor cube beside the post: its two corners at the post are darker.
    var top: [Int] = []
    for first in stride(from: 0, to: mesh.positions.count, by: 4) {
        var centre = SIMD3<Float>(0, 0, 0)
        for corner in first..<(first + 4) { centre += mesh.positions[corner] }
        centre /= 4
        if centre == SIMD3<Float>(1.5, 1, 2.5) { top = Array(first..<(first + 4)) }
    }
    #expect(top.count == 4)
    #expect(top.filter { mesh.occlusion[$0] == 2 }.count == 2)
    #expect(top.filter { mesh.occlusion[$0] == 3 }.count == 2)
    let open = VoxelColor(0x808080).linear.x
    #expect(top.contains { abs(mesh.colors[$0].x - open * 0.85) < 1e-6 })
}

@Test func aCubesShadeStaysWithinTheJitter() {
    var grid = VoxelGrid(nx: 12, ny: 1, nz: 12)
    for x in 1...10 { for z in 1...10 { grid[x, 0, z] = 1 } }
    let mesh = voxelMesh(grid, size: 1, origin: .zero, palette: grey, jitter: 0.07)
    let open = VoxelColor(0x808080).linear.x
    let tops = mesh.colors.indices.filter { mesh.occlusion[$0] == 3 }.map { mesh.colors[$0].x / open }
    #expect(tops.allSatisfy { $0 > 0.929 && $0 < 1.071 })
    #expect(Set(tops.map { ($0 * 1000).rounded() }).count > 20)
}
