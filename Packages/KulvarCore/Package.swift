// swift-tools-version: 6.0
import PackageDescription

// Dependencies point one way: Model at the bottom, Sync at the top. Only Storage knows about SQLite.
let package = Package(
    name: "KulvarCore",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(
            name: "KulvarCore",
            targets: [
                "KulvarModel", "KulvarFIT", "KulvarGarmin", "KulvarStorage",
                "KulvarSync", "KulvarStats", "KulvarDemo",
            ])
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0")
    ],
    targets: [
        .target(name: "KulvarModel"),
        .target(name: "KulvarFIT", dependencies: ["KulvarModel"]),
        .target(name: "KulvarGarmin", dependencies: ["KulvarModel", "KulvarFIT"]),
        .target(
            name: "KulvarStorage",
            dependencies: ["KulvarModel", .product(name: "GRDB", package: "GRDB.swift")]),
        .target(
            name: "KulvarSync",
            dependencies: ["KulvarModel", "KulvarFIT", "KulvarGarmin", "KulvarStorage"]),
        .target(name: "KulvarStats", dependencies: ["KulvarModel"]),
        .target(
            name: "KulvarDemo",
            dependencies: ["KulvarModel", "KulvarFIT", "KulvarGarmin"],
            resources: [.process("Resources")]),
        .testTarget(name: "KulvarFITTests", dependencies: ["KulvarFIT"]),
        .testTarget(name: "KulvarGarminTests", dependencies: ["KulvarGarmin"]),
        .testTarget(
            name: "KulvarStorageTests",
            dependencies: ["KulvarStorage", .product(name: "GRDB", package: "GRDB.swift")]),
        .testTarget(name: "KulvarSyncTests", dependencies: ["KulvarSync"]),
        .testTarget(
            name: "KulvarDemoTests", dependencies: ["KulvarDemo", "KulvarSync", "KulvarStats"]),
        .testTarget(name: "KulvarStatsTests", dependencies: ["KulvarStats"]),
    ]
)
