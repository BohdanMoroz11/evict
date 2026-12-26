// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "EvictCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "EvictCore", targets: ["EvictCore"]),
    ],
    targets: [
        .target(name: "EvictCore"),
        .executableTarget(name: "evict-replay", dependencies: ["EvictCore"]),
        .testTarget(name: "EvictCoreTests", dependencies: ["EvictCore"]),
    ]
)
