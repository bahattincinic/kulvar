// swift-tools-version: 6.0
import PackageDescription

// Dependencies point one way: Model at the bottom, Sync at the top. Only Storage knows about SQLite.
let package = Package(
    name: "KulvarCore",
    platforms: [.macOS(.v15), .iOS(.v18), .watchOS(.v11)],
    products: [
        .library(
            name: "KulvarCore",
            targets: [
                "KulvarModel", "KulvarConnect", "KulvarFIT", "KulvarRecording", "KulvarGarmin", "KulvarHealth",
                "KulvarPolar", "KulvarStorage", "KulvarSync", "KulvarStats", "KulvarWorkouts", "KulvarDemo",
            ]),
        // All a watch needs.
        .library(name: "KulvarStats", targets: ["KulvarModel", "KulvarStats"]),
        // Apart from the rest, because only the Mac app needs it.
        .library(name: "KulvarMCP", targets: ["KulvarMCP"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk.git", from: "1.0.0"),
    ],
    targets: [
        .target(name: "KulvarModel"),
        .target(name: "KulvarFIT", dependencies: ["KulvarModel"]),
        .target(name: "KulvarConnect"),
        .target(name: "KulvarGarmin", dependencies: ["KulvarModel", "KulvarConnect", "KulvarFIT"]),
        // Puts a recording together from separate readings, whoever took them.
        .target(name: "KulvarRecording", dependencies: ["KulvarModel", "KulvarStats"]),
        .target(name: "KulvarHealth", dependencies: ["KulvarModel", "KulvarRecording"]),
        .target(name: "KulvarPolar", dependencies: ["KulvarModel", "KulvarConnect", "KulvarRecording"]),
        .target(
            name: "KulvarStorage",
            dependencies: ["KulvarModel", "KulvarFIT", .product(name: "GRDB", package: "GRDB.swift")]),
        .target(
            name: "KulvarSync",
            dependencies: [
                "KulvarModel", "KulvarFIT", "KulvarGarmin", "KulvarHealth", "KulvarPolar", "KulvarRecording",
                "KulvarStats", "KulvarStorage",
            ]),
        .target(name: "KulvarStats", dependencies: ["KulvarModel"]),
        // Planned sessions: what they are made of, and the files that carry them elsewhere.
        .target(
            name: "KulvarWorkouts", dependencies: ["KulvarModel", "KulvarConnect", "KulvarFIT", "KulvarStats"],
            resources: [.process("Resources")]),
        .target(
            name: "KulvarDemo",
            dependencies: ["KulvarModel", "KulvarConnect", "KulvarFIT", "KulvarGarmin", "KulvarHealth", "KulvarPolar", "KulvarRecording"],
            resources: [.process("Resources")]),
        .target(
            name: "KulvarMCP",
            dependencies: [
                "KulvarModel", "KulvarStats", "KulvarStorage", .product(name: "MCP", package: "swift-sdk"),
            ],
            resources: [.copy("Resources/view.html")]),
        .testTarget(name: "KulvarConnectTests", dependencies: ["KulvarConnect"]),
        .testTarget(name: "KulvarFITTests", dependencies: ["KulvarFIT"]),
        .testTarget(name: "KulvarGarminTests", dependencies: ["KulvarGarmin"]),
        .testTarget(name: "KulvarPolarTests", dependencies: ["KulvarPolar"]),
        .testTarget(name: "KulvarRecordingTests", dependencies: ["KulvarRecording"]),
        .testTarget(name: "KulvarHealthTests", dependencies: ["KulvarHealth"]),
        .testTarget(
            name: "KulvarStorageTests",
            dependencies: ["KulvarStorage", "KulvarFIT", .product(name: "GRDB", package: "GRDB.swift")]),
        .testTarget(name: "KulvarSyncTests", dependencies: ["KulvarSync"]),
        .testTarget(
            name: "KulvarDemoTests",
            dependencies: ["KulvarDemo", "KulvarSync", "KulvarStats", "KulvarPolar", "KulvarStorage"]),
        .testTarget(
            name: "KulvarMCPTests", dependencies: ["KulvarMCP", "KulvarDemo", "KulvarSync"]),
        .testTarget(name: "KulvarWorkoutsTests", dependencies: ["KulvarWorkouts"]),
        .testTarget(name: "KulvarStatsTests", dependencies: ["KulvarStats"]),
    ]
)
