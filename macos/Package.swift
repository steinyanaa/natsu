// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NatsuCore",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "NatsuCore",
            targets: ["NatsuCore"]
        )
    ],
    targets: [
        .target(
            name: "NatsuCore",
            path: "Sources/NatsuCore"
        ),
        .testTarget(
            name: "NatsuCoreTests",
            dependencies: ["NatsuCore"],
            path: "Tests/NatsuCoreTests"
        )
    ]
)
