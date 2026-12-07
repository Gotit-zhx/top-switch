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
        ),
        .executable(
            name: "TopSwitchTests",
            targets: ["TopSwitchTests"]
        )
    ],
    targets: [
        .target(
            name: "TopSwitchCore",
            path: "Sources/TopSwitchCore",
            resources: [
                .process("Resources")
            ]
        ),
        .executableTarget(
            name: "TopSwitch",
            dependencies: ["TopSwitchCore"],
            path: "Sources/TopSwitch"
        ),
        .executableTarget(
            name: "TopSwitchTests",
            dependencies: ["TopSwitchCore"],
            path: "Sources/TopSwitchTests"
        )
    ]
)
