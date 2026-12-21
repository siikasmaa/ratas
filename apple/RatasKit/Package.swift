// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RatasKit",
    platforms: [.iOS(.v17), .tvOS(.v17), .macOS(.v14)],
    products: [.library(name: "RatasKit", targets: ["RatasKit"])],
    targets: [
        .target(name: "RatasKit"),
        // Draws a picture of a world without a graphics card, to look at what the package builds.
        .executableTarget(name: "voxel-still", dependencies: ["RatasKit"]),
        .testTarget(name: "RatasKitTests", dependencies: ["RatasKit"]),
    ]
)
