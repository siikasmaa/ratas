// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RatasKit",
    platforms: [.iOS(.v17), .tvOS(.v17), .macOS(.v14)],
    products: [.library(name: "RatasKit", targets: ["RatasKit"])],
    targets: [
        .target(name: "RatasKit"),
        .testTarget(name: "RatasKitTests", dependencies: ["RatasKit"]),
    ]
)
