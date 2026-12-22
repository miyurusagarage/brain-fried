// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BrainFried",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Egg"),
        .testTarget(name: "EggTests", dependencies: ["Egg"]),
    ]
)
