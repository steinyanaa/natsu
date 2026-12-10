// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NatsuReader",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "NatsuCore",
            targets: ["NatsuCore"]
        ),
        .library(
            name: "NatsuReaderUI",
            targets: ["NatsuReaderUI"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", from: "0.9.19")
    ],
    targets: [
        .target(
            name: "CLibMobi",
            path: "Sources/CLibMobi",
            publicHeadersPath: "include",
            cSettings: [
                .headerSearchPath("include"),
                .unsafeFlags(["-std=c99"])
            ]
        ),
        .target(
            name: "NatsuCore",
            dependencies: [
                "CLibMobi",
                .product(name: "ZIPFoundation", package: "ZIPFoundation")
            ],
            path: "Sources/NatsuCore"
        ),
        .target(
            name: "NatsuReaderUI",
            dependencies: [
                "NatsuCore"
            ],
            path: "Sources/NatsuReaderUI"
        ),
        .testTarget(
            name: "NatsuCoreTests",
            dependencies: [
                "NatsuCore",
                .product(name: "ZIPFoundation", package: "ZIPFoundation")
            ],
            path: "Tests/NatsuCoreTests"
        )
    ]
)
