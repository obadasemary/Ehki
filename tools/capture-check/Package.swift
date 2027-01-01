// swift-tools-version: 6.0
import PackageDescription

let root = Context.packageDirectory
let hears = Context.environment["CAPTURE_CHECK_LISTENER"] == "1"

var targets: [Target] = [
    .target(name: "CaptureKit", swiftSettings: [.unsafeFlags(["-O"], .when(configuration: .debug))]),
    .target(name: "CaptureHardware", dependencies: ["CaptureKit"], swiftSettings: [.swiftLanguageMode(.v5)]),
    .executableTarget(
        name: "CaptureCheck",
        dependencies: ["CaptureKit", "CaptureHardware"] + (hears ? ["Listener"] : []),
        swiftSettings: hears ? [.define("LISTENER")] : []
    ),
    .testTarget(name: "CaptureKitTests", dependencies: ["CaptureKit"]),
]

if hears {
    targets += [
        .target(name: "CListener"),
        .target(
            name: "Listener",
            dependencies: ["CListener", "CaptureKit"],
            linkerSettings: [.unsafeFlags(["-L\(root)/Vendor", "-ltinyasr"])]
        ),
    ]
}

let package = Package(name: "CaptureCheck", platforms: [.macOS(.v15)], targets: targets)
