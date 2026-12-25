// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DrinkingWater",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(
            url: "https://github.com/KrishKrosh/OpenMultitouchSupport.git",
            revision: "fb6991fa1ece8c5faa8eef49190beb2baf071694"
        )
    ],
    targets: [
        .executableTarget(name: "DrinkingWater", dependencies: ["OpenMultitouchSupport"]),
        .testTarget(name: "DrinkingWaterTests", dependencies: ["DrinkingWater"]),
    ]
)
