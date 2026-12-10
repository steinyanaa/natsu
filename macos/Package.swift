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
        ),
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
        ),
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
            name: "CLibUnrar",
            path: "Sources/CLibUnrar",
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
                "CLibUnrar",
                .product(name: "ZIPFoundation", package: "ZIPFoundation")
            ],
            path: "Sources/NatsuCore",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .target(
            name: "NatsuReaderUI",
            dependencies: [
                "NatsuCore"
            ],
            path: "Sources/NatsuReaderUI",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "NatsuCoreTests",
            dependencies: [
                "NatsuCore",
                "CLibUnrar",
                .product(name: "ZIPFoundation", package: "ZIPFoundation")
            ],
            path: "Tests/NatsuCoreTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "NatsuReaderUITests",
            dependencies: [
                "NatsuReaderUI",
                "NatsuCore",
                .product(name: "ZIPFoundation", package: "ZIPFoundation")
            ],
            path: "Tests/NatsuReaderUITests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
