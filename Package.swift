// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PocketShelf",
    platforms: [.macOS(.v11)],
    targets: [
        .target(name: "PocketShelfCore"),
        .executableTarget(name: "PocketShelf", dependencies: ["PocketShelfCore"]),
        .testTarget(name: "PocketShelfCoreTests", dependencies: ["PocketShelfCore", "PocketShelf"], exclude: ["fake-ipatool"]),
    ]
)
