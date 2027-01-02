// swift-tools-version: 6.0
import PackageDescription

let vendor = Context.packageDirectory + "/Vendor"

let package = Package(
    name: "Ehki",
    platforms: [.macOS(.v15)],
    dependencies: [.package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.2")],
    targets: [
        .target(name: "CTinyASR", exclude: ["LICENSE"]),
        .binaryTarget(name: "CTranscribe", path: "Vendor/transcribe/TranscribeCpp.xcframework"),
        .executableTarget(
            name: "EhkiListener",
            dependencies: ["CTranscribe"],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .target(name: "EhkiCore"),
        .target(
            name: "EhkiEngines",
            dependencies: ["CTinyASR", "EhkiCore"],
            linkerSettings: [.unsafeFlags(["-L\(vendor)/tinyasr", "-ltinyasr"])]
        ),
        .target(name: "EhkiLibrary", dependencies: ["EhkiCore"]),
        .target(name: "EhkiSync", dependencies: ["EhkiCore", "EhkiLibrary"]),
        .target(name: "EhkiTranslation", dependencies: ["EhkiCore", "EhkiEngines"]),
        .target(name: "EhkiMeetings", dependencies: ["EhkiCore", "EhkiEngines", "EhkiLibrary"]),
        .target(name: "EhkiMeetingSound", dependencies: ["EhkiMeetings"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(
            name: "Ehki",
            dependencies: [
                "EhkiCore", "EhkiEngines", "EhkiLibrary", "EhkiMeetings", "EhkiMeetingSound", "EhkiSync", "EhkiTranslation",
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "EhkiCoreTests", dependencies: ["EhkiCore"]),
        .testTarget(name: "EhkiTests", dependencies: ["Ehki", "EhkiCore", "EhkiLibrary", "EhkiMeetings", "EhkiSync"]),
        .testTarget(name: "EhkiLibraryTests", dependencies: ["EhkiLibrary"]),
        .testTarget(name: "EhkiSyncTests", dependencies: ["EhkiSync"]),
        .testTarget(name: "EhkiTranslationTests", dependencies: ["EhkiTranslation"]),
        .testTarget(name: "EhkiEnginesTests", dependencies: ["EhkiEngines", "EhkiListener"]),
        .testTarget(name: "EhkiMeetingsTests", dependencies: ["EhkiMeetings", "EhkiTranslation", "EhkiListener"]),
    ]
)
