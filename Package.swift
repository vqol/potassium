// swift-tools-version: 6.2
import PackageDescription

let settings: [SwiftSetting] = [.swiftLanguageMode(.v5), .enableUpcomingFeature("BareSlashRegexLiterals")]

var targets: [Target] = [
    // everything that can be tested without a window
    .target(name: "PotassiumCore", swiftSettings: settings),
    .testTarget(
        name: "PotassiumCoreTests",
        dependencies: ["PotassiumCore"],
        swiftSettings: settings
    ),
]

#if os(macOS)
targets.append(.executableTarget(
    name: "Potassium",
    dependencies: ["PotassiumCore"],
    swiftSettings: settings
))
#elseif os(Windows)
targets += [
    // the parts of windows that swift can't reach by itself
    .target(
        name: "CWindows",
        cxxSettings: [.define("UNICODE"), .define("_UNICODE"), .define("NOMINMAX")],
        linkerSettings: ["user32", "gdi32", "shell32", "ole32", "oleaut32", "uuid", "d2d1", "dwrite", "windowscodecs", "dwmapi", "shcore", "shlwapi", "winhttp", "ws2_32", "powrprof", "advapi32", "imm32"].map { .linkedLibrary($0) }
    ),
    .executableTarget(
        name: "PotassiumWindows",
        dependencies: ["PotassiumCore", "CWindows"],
        swiftSettings: settings,
        // a window, not a console
        linkerSettings: [.unsafeFlags(["-Xlinker", "/SUBSYSTEM:WINDOWS", "-Xlinker", "/ENTRY:mainCRTStartup"])]
    ),
]
#endif

let package = Package(
    name: "Potassium",
    platforms: [.macOS(.v26)],
    targets: targets,
    cxxLanguageStandard: .cxx17
)
