// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CapyApp",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "MemoryCore"),
        .executableTarget(name: "CapyApp", dependencies: ["MemoryCore"]),
        .testTarget(name: "MemoryCoreTests", dependencies: ["MemoryCore"])
    ]
)
