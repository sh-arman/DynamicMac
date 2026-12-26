// swift-tools-version: 6.2

import PackageDescription

let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]
let mainActor = strict + [.defaultIsolation(MainActor.self)]

let package = Package(
    name: "DynamicMacKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "AppShell", targets: ["AppShell"])
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift", exact: "7.12.0")
    ],
    targets: [
        .target(name: "CoreKit", swiftSettings: strict),
        .target(name: "DesignSystem", dependencies: ["CoreKit"], swiftSettings: mainActor),
        .target(
            name: "PersistenceKit",
            dependencies: ["CoreKit", .product(name: "GRDB", package: "GRDB.swift")],
            swiftSettings: strict
        ),
        .target(name: "PlatformKit", dependencies: ["CoreKit"], swiftSettings: strict),
        .target(name: "DropletKit", dependencies: ["CoreKit"], swiftSettings: mainActor),
        .target(
            name: "IslandKit", dependencies: ["CoreKit", "DesignSystem", "DropletKit"], swiftSettings: mainActor),
        .target(
            name: "ClipboardKit",
            dependencies: ["CoreKit", "DesignSystem", "DropletKit", "PersistenceKit", "PlatformKit"],
            swiftSettings: mainActor
        ),
        .target(
            name: "TrayKit",
            dependencies: ["CoreKit", "DesignSystem", "DropletKit", "PersistenceKit", "PlatformKit"],
            swiftSettings: mainActor
        ),
        .target(
            name: "NotesKit",
            dependencies: ["CoreKit", "DesignSystem", "DropletKit", "PersistenceKit"],
            swiftSettings: mainActor
        ),
        .target(
            name: "CalculatorKit", dependencies: ["CoreKit", "DesignSystem", "DropletKit"], swiftSettings: mainActor),
        .target(
            name: "CleanKit", dependencies: ["CoreKit", "DesignSystem", "DropletKit", "PlatformKit"],
            swiftSettings: mainActor),
        .target(
            name: "CaptureKit",
            dependencies: ["ClipboardKit", "CoreKit", "PersistenceKit", "PlatformKit"],
            swiftSettings: mainActor
        ),
        .target(
            name: "BuiltInDroplets", dependencies: ["CoreKit", "DesignSystem", "DropletKit", "PlatformKit"],
            swiftSettings: mainActor),
        .target(
            name: "AppShell",
            dependencies: [
                "BuiltInDroplets", "CalculatorKit", "CaptureKit", "CleanKit", "ClipboardKit", "CoreKit", "DesignSystem",
                "DropletKit", "IslandKit", "NotesKit", "PersistenceKit", "PlatformKit", "TrayKit",
            ],
            resources: [.process("Resources")],
            swiftSettings: mainActor
        ),
        .target(name: "TestSupport", path: "Tests/TestSupport", swiftSettings: strict),
        .testTarget(
            name: "PersistenceKitTests",
            dependencies: ["PersistenceKit", .product(name: "GRDB", package: "GRDB.swift")],
            swiftSettings: strict
        ),
        .testTarget(name: "IslandKitTests", dependencies: ["IslandKit", "TestSupport"], swiftSettings: mainActor),
        .testTarget(
            name: "ClipboardKitTests", dependencies: ["ClipboardKit", "TestSupport"], swiftSettings: mainActor),
        .testTarget(
            name: "TrayKitTests",
            dependencies: ["TestSupport", "TrayKit", "PersistenceKit", .product(name: "GRDB", package: "GRDB.swift")],
            swiftSettings: mainActor),
        .testTarget(
            name: "NotesKitTests", dependencies: ["CoreKit", "NotesKit", "PersistenceKit", "TestSupport"],
            swiftSettings: mainActor),
        .testTarget(
            name: "CalculatorKitTests", dependencies: ["CalculatorKit", "CoreKit", "TestSupport"],
            swiftSettings: mainActor),
        .testTarget(name: "CleanKitTests", dependencies: ["CleanKit", "TestSupport"], swiftSettings: mainActor),
        .testTarget(
            name: "AppShellTests",
            dependencies: [
                "AppShell", "BuiltInDroplets", "CaptureKit", "CleanKit", "ClipboardKit", "CoreKit", "DesignSystem",
                "DropletKit", "IslandKit", "PersistenceKit", "PlatformKit", "TestSupport",
            ],
            swiftSettings: mainActor),
    ]
)
