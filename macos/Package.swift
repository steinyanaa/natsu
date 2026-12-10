// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NatsuMac",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "NatsuLibraryEngine",
            targets: ["NatsuLibraryEngine"]
        )
    ],
    targets: [
        .target(
            name: "NatsuLibraryEngine",
            path: "Sources/NatsuLibraryEngine"
        ),
        .testTarget(
            name: "NatsuLibraryEngineTests",
            dependencies: ["NatsuLibraryEngine"],
            path: "Tests/NatsuLibraryEngineTests"
        )
    ]
)
