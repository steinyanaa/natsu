// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NatsuMac",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "NatsuMacCore",
            targets: ["NatsuMacCore"]
        ),
        .executable(
            name: "NatsuMac",
            targets: ["NatsuMac"]
        )
    ],
    targets: [
        .target(
            name: "NatsuMacCore",
            path: "Sources/NatsuMacCore"
        ),
        .executableTarget(
            name: "NatsuMac",
            dependencies: ["NatsuMacCore"],
            path: "Sources/NatsuMac"
        ),
        .testTarget(
            name: "NatsuMacTests",
            dependencies: ["NatsuMacCore"],
            path: "Tests/NatsuMacTests"
        )
    ]
)
