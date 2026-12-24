// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "GlassSolitaire",
    platforms: [
        .macOS("27.0")
    ],
    products: [
        .library(name: "GlassSolitaireEngine", targets: ["GlassSolitaireEngine"]),
        .executable(name: "GlassSolitaireApp", targets: ["GlassSolitaireApp"]),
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
            name: "GlassSolitaireApp",
            dependencies: ["GlassSolitaireEngine"],
            path: "Sources/GlassSolitaireApp",
            // SwiftPM does not compile .metal files. The shader source ships as a resource so
            // `swift run` / `swift test` can compile it at runtime; scripts/build-app.sh compiles
            // it into default.metallib for the app bundle.
            resources: [.copy("Shaders")],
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
        ),
        .testTarget(
            name: "GlassSolitaireAppTests",
            dependencies: ["GlassSolitaireApp"],
            path: "Tests/GlassSolitaireAppTests",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
