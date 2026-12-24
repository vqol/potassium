// swift-tools-version: 6.2
import PackageDescription

let settings: [SwiftSetting] = [.swiftLanguageMode(.v5), .enableUpcomingFeature("BareSlashRegexLiterals")]

let package = Package(
    name: "Potassium",
    platforms: [.macOS(.v26)],
    targets: [
        // everything that can be tested without a window
        .target(name: "PotassiumCore", swiftSettings: settings),
        .executableTarget(
            name: "Potassium",
            dependencies: ["PotassiumCore"],
            swiftSettings: settings
        ),
        .testTarget(
            name: "PotassiumCoreTests",
            dependencies: ["PotassiumCore"],
            swiftSettings: settings
        ),
    ]
)
