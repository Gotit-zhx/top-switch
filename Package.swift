// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TopSwitch",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "TopSwitchCore",
            targets: ["TopSwitchCore"]
        ),
        .executable(
            name: "TopSwitch",
            targets: ["TopSwitch"]
        )
    ],
    targets: [
        .target(
            name: "TopSwitchCore",
            path: "Sources/TopSwitchCore",
            resources: [
                .process("Resources")
            ],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .target(
            name: "TopSwitchApp",
            dependencies: ["TopSwitchCore"],
            path: "Sources/TopSwitchApp",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .executableTarget(
            name: "TopSwitch",
            dependencies: ["TopSwitchApp", "TopSwitchCore"],
            path: "Sources/TopSwitch",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "TopSwitchCoreTests",
            dependencies: ["TopSwitchCore"],
            path: "Tests/TopSwitchCoreTests",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "TopSwitchAppTests",
            dependencies: ["TopSwitchApp", "TopSwitchCore"],
            path: "Tests/TopSwitchAppTests",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        )
    ]
)
