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
        .library(
            name: "NatsuLibraryEngine",
            targets: ["NatsuLibraryEngine"]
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
        .target(
            name: "NatsuLibraryEngine",
            path: "Sources/NatsuLibraryEngine"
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
        ),
        .testTarget(
            name: "NatsuLibraryEngineTests",
            dependencies: ["NatsuLibraryEngine"],
            path: "Tests/NatsuLibraryEngineTests"
        )
    ]
)
