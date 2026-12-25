// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "GlassSolitaireEngine",
    platforms: [
        .macOS("27.0")
    ],
    products: [
        .library(name: "GlassSolitaireEngine", targets: ["GlassSolitaireEngine"]),
        .executable(name: "SolvableDealTool", targets: ["SolvableDealTool"])
    ],
    targets: [
        .target(
            name: "GlassSolitaireEngine",
            path: "Sources/GlassSolitaireEngine",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "SolvableDealTool",
            dependencies: ["GlassSolitaireEngine"],
            path: "Sources/SolvableDealTool",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "GlassSolitaireEngineTests",
            dependencies: ["GlassSolitaireEngine"],
            path: "Tests/GlassSolitaireEngineTests",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
