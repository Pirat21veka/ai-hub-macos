// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AIHub",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "AIHubCore", targets: ["AIHubCore"]),
        .executable(name: "AIHub", targets: ["AIHub"])
    ],
    targets: [
        .target(name: "AIHubCore"),
        .executableTarget(name: "AIHub", dependencies: ["AIHubCore"]),
        .testTarget(name: "AIHubCoreTests", dependencies: ["AIHubCore"]),
        .testTarget(name: "AIHubSnapshotTests", dependencies: ["AIHub", "AIHubCore"])
    ]
)
