// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "NatsuCore",
    platforms: [
        .macOS(.v13)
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
            dependencies: []
        ),
        .testTarget(
            name: "NatsuCoreTests",
            dependencies: ["NatsuCore"]
        )
    ]
)
