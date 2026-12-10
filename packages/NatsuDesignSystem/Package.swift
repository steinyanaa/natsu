// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NatsuDesignSystem",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "NatsuDesignSystem",
            targets: ["NatsuDesignSystem"]
        )
    ],
    targets: [
        .target(
            name: "NatsuDesignSystem",
            path: "Sources/NatsuDesignSystem"
        ),
        .testTarget(
            name: "NatsuDesignSystemTests",
            dependencies: ["NatsuDesignSystem"],
            path: "Tests/NatsuDesignSystemTests"
        )
    ]
)
