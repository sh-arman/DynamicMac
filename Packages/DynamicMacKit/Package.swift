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
        .target(name: "DesignSystem", swiftSettings: mainActor),
        .target(
            name: "PersistenceKit",
            dependencies: ["CoreKit", .product(name: "GRDB", package: "GRDB.swift")],
            swiftSettings: strict
        ),
        .target(name: "PlatformKit", dependencies: ["CoreKit"], swiftSettings: strict),
        .target(
            name: "AppShell",
            dependencies: ["CoreKit", "DesignSystem", "PersistenceKit", "PlatformKit"],
            swiftSettings: mainActor
        ),
        .testTarget(
            name: "PersistenceKitTests",
            dependencies: ["PersistenceKit", .product(name: "GRDB", package: "GRDB.swift")],
            swiftSettings: strict
        ),
        .testTarget(name: "AppShellTests", dependencies: ["AppShell"], swiftSettings: mainActor),
    ]
)
