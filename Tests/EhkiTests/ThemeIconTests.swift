@testable import Ehki
import AppKit
import Foundation
import Testing

private final class FakeTile: NSDockTile {
    private(set) var draws = 0
    private var view: NSView?
    override var size: NSSize { NSSize(width: 128, height: 128) }
    override var contentView: NSView? {
        get { view }
        set { view = newValue }
    }
    override func display() { draws += 1 }
}

@MainActor
@Suite(.serialized)
struct ThemeIconTests {
    private static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private static func info(_ name: String) throws -> [String: Any] {
        try #require(NSDictionary(contentsOf: root.appending(path: "Resources/\(name)")) as? [String: Any])
    }

    private static func pixels(_ picture: NSBitmapImageRep) -> [Double] {
        (0..<picture.pixelsHigh).flatMap { y in
            (0..<picture.pixelsWide).flatMap { x in
                let color = picture.colorAt(x: x, y: y)!
                return [color.redComponent, color.greenComponent, color.blueComponent].map { Double($0 * color.alphaComponent) }
            }
        }
    }

    private static func run(_ tool: String, _ arguments: String...) throws {
        let process = try Process.run(URL(filePath: tool), arguments: arguments)
        process.waitUntilExit()
        try #require(process.terminationStatus == 0)
    }

    @Test func nabraKeepsTheFirstIcon() {
        #expect(ThemeIcon.named(.nabra) == ThemeIcon(light: 0x244282, deep: 0x0A1226, border: 0xFFFFFF, mark: .night))
    }

    @Test(arguments: ThemeName.allCases)
    func theMarkHasTheColoursOfItsTheme(name: ThemeName) {
        let theme = Theme.named(name)
        #expect([theme.light.mark, theme.dark.mark].contains(ThemeIcon.named(name).mark))
    }

    @Test(arguments: [32, 64, 128])
    func noTwoIconsLookAlike(side: Int) {
        let all = ThemeName.allCases.map { (name: $0, pixels: Self.pixels(ThemeIcon.named($0).bitmap(side))) }
        for (index, one) in all.enumerated() {
            for other in all.dropFirst(index + 1) {
                let apart = zip(one.pixels, other.pixels).map { abs($0 - $1) }.reduce(0, +) / Double(one.pixels.count)
                #expect(apart > 0.05, "\(one.name) and \(other.name)")
            }
        }
    }

    @Test func theIconChangesWithTheTheme() async throws {
        let suite = "ehki.tests.\(UUID().uuidString)"
        let folder = URL.temporaryDirectory.appending(path: suite)
        defer {
            UserDefaults.standard.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: folder)
        }
        var shown: [ThemeName] = []
        var place = Place(folder: folder, defaults: UserDefaults(suiteName: suite)!, listensToKeys: false)
        place.openLibrary = { MemoryLibrary() }
        place.showTheme = { shown.append($0) }
        let model = AppModel(place: place)
        model.followTheme()
        #expect(shown == [.nabra])
        for theme in [ThemeName.sand, .ink, .nabra] {
            model.settings.theme = theme
            for _ in 0..<100 where shown.last != theme { try await Task.sleep(for: .milliseconds(10)) }
            #expect(shown.last == theme)
        }
        model.settings.lightOrDark = .dark
        try await Task.sleep(for: .milliseconds(50))
        #expect(shown == [.nabra, .sand, .ink, .nabra])
        model.windows.onShow?()
        #expect(shown.count == 5)
    }

    @Test func messagesShowTheIconOfTheTheme() throws {
        func colors() throws -> [NSColor] {
            try [NSImage(named: NSImage.applicationIconName), NSAlert().icon].map { picture in
                let found = try #require(picture?.cgImage(forProposedRect: nil, context: nil, hints: nil))
                return try #require(NSBitmapImageRep(cgImage: found).colorAt(x: found.width / 2, y: found.height / 6)?.usingColorSpace(.sRGB))
            }
        }
        defer { ThemeIcon.show(.nabra) }
        for _ in 0..<2 {
            ThemeIcon.show(.sand)
            #expect(try colors().allSatisfy { $0.redComponent > 0.85 && $0.blueComponent < 0.85 })
            ThemeIcon.show(.nabra)
            #expect(try colors().allSatisfy { $0.redComponent < 0.3 && $0.blueComponent > $0.redComponent })
        }
    }

    @Test func theDockAndTheAppNameTheSameThings() throws {
        let (app, tile) = (try Self.info("Info.plist"), try Self.info("DockTile-Info.plist"))
        #expect(tile["EhkiApp"] as? String == app["CFBundleIdentifier"] as? String)
        #expect(app["NSDockTilePlugIn"] as? String == "\(tile["CFBundleExecutable"] as? String ?? "").docktileplugin")
    }

    @Test func theClosedAppShowsTheChosenTheme() async throws {
        let domain = "ehki.tests.\(UUID().uuidString)"
        let bundle = URL.temporaryDirectory.appending(path: "\(domain).docktileplugin")
        defer {
            UserDefaults.standard.removePersistentDomain(forName: domain)
            try? FileManager.default.removeItem(at: .libraryDirectory.appending(path: "Preferences/\(domain).plist"))
            try? FileManager.default.removeItem(at: bundle)
        }
        let (programs, pictures) = (bundle.appending(path: "Contents/MacOS"), bundle.appending(path: "Contents/Resources"))
        for folder in [programs, pictures] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        var info = try Self.info("DockTile-Info.plist")
        (info["EhkiApp"], info["CFBundleIdentifier"]) = (domain, "\(domain).tile")
        try (info as NSDictionary).write(to: bundle.appending(path: "Contents/Info.plist"))
        for name in ThemeName.allCases {
            try ThemeIcon.named(name).bitmap(64).representation(using: .png, properties: [:])!.write(to: pictures.appending(path: "\(name.rawValue).png"))
        }
        try Self.run(
            "/usr/bin/clang", "-bundle", "-fobjc-arc", "-framework", "AppKit", "-o", programs.appending(path: "EhkiDockTile").path,
            Self.root.appending(path: "Sources/EhkiDockTile/DockTile.m").path
        )
        let type = try #require(Bundle(url: bundle)?.principalClass as? NSObject.Type)
        let plugIn = try #require(type.init() as? NSDockTilePlugIn)
        let tile = FakeTile()
        func choose(_ theme: String?, draws isDrawn: Bool = true) async throws {
            let draws = tile.draws
            CFPreferencesSetAppValue("theme" as CFString, theme as CFString?, domain as CFString)
            CFPreferencesAppSynchronize(domain as CFString)
            DistributedNotificationCenter.default().postNotificationName(.init("\(domain).theme"), object: nil, deliverImmediately: true)
            guard isDrawn else { return try await Task.sleep(for: .milliseconds(200)) }
            for _ in 0..<100 where tile.draws == draws { try await Task.sleep(for: .milliseconds(20)) }
        }
        func shows(_ name: ThemeName) throws -> Bool {
            let wanted = try Data(contentsOf: pictures.appending(path: "\(name.rawValue).png"))
            let picture = (tile.contentView as? NSImageView)?.image?.tiffRepresentation
            return picture != nil && picture == NSImage(data: wanted)?.tiffRepresentation
        }
        plugIn.setDockTile(tile)
        #expect(tile.contentView == nil)
        for name in [ThemeName.sand, .solarized, .hibiscus, .ink, .nabra] {
            try await choose(name.rawValue)
            #expect(try shows(name), "\(name)")
        }
        try await choose("sand")
        try FileManager.default.removeItem(at: pictures.appending(path: "ink.png"))
        try await choose("ink", draws: false)
        #expect(try shows(.sand))
        try await choose("../../gone")
        #expect(try shows(.nabra))
        plugIn.setDockTile(nil)
        try await choose("sand", draws: false)
        #expect(try shows(.nabra))
        plugIn.setDockTile(tile)
        #expect(try shows(.sand))
    }
}
