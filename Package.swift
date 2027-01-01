// swift-tools-version: 6.0
import PackageDescription

let vendor = Context.packageDirectory + "/Vendor"

let package = Package(
    name: "Ehki",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "CTinyASR"),
        .target(name: "EhkiCore"),
        .target(
            name: "EhkiEngines",
            dependencies: ["CTinyASR", "EhkiCore"],
            linkerSettings: [.unsafeFlags(["-L\(vendor)/tinyasr", "-ltinyasr"])]
        ),
        .target(name: "EhkiLibrary", dependencies: ["EhkiCore"]),
        .executableTarget(name: "Ehki", dependencies: ["EhkiCore", "EhkiEngines", "EhkiLibrary"]),
        .testTarget(name: "EhkiCoreTests", dependencies: ["EhkiCore"]),
        .testTarget(name: "EhkiTests", dependencies: ["Ehki", "EhkiCore", "EhkiLibrary"]),
        .testTarget(name: "EhkiLibraryTests", dependencies: ["EhkiLibrary"]),
        .testTarget(name: "EhkiEnginesTests", dependencies: ["EhkiEngines"]),
    ]
)
