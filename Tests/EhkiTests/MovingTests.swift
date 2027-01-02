@testable import Ehki
import Foundation
import Testing

struct MovingTests {
    private let root = URL.temporaryDirectory.appending(path: "ehki-moving-\(UUID().uuidString)").resolvingSymlinksInPath()

    private func app(_ folder: String, build: Int, id: String = "ehki.test") throws -> URL {
        let app = root.appending(path: "\(folder)/Ehki.app")
        let contents = app.appending(path: "Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": id, "CFBundleVersion": String(build)] as NSDictionary
        try info.write(to: contents.appending(path: "Info.plist"))
        return app
    }

    private func build(_ app: URL) -> String? {
        NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))?["CFBundleVersion"] as? String
    }

    private var moving: Moving { Moving(applications: root.appending(path: "Applications"), passing: [root.appending(path: "Downloads")]) }

    private func check(_ body: () throws -> Void) throws {
        try FileManager.default.createDirectory(at: root.appending(path: "Applications"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try body()
        let left = try FileManager.default.contentsOfDirectory(atPath: root.appending(path: "Applications").path)
        #expect(left == ["Ehki.app"])
    }

    @Test func onlyPassingPlacesAreLeft() {
        let moving = Moving()
        #expect(moving.home(for: .downloadsDirectory.appending(path: "Ehki.app"))?.path == "/Applications/Ehki.app")
        #expect(moving.home(for: URL(filePath: "/private/var/folders/x/T/AppTranslocation/1/d/Ehki.app")) != nil)
        #expect(moving.home(for: URL(filePath: "/Volumes/Ehki/Ehki.app")) != nil)
        #expect(moving.home(for: URL(filePath: "/Applications/Ehki.app")) == nil)
        #expect(moving.home(for: .homeDirectory.appending(path: "Applications/Ehki.app")) == nil)
        #expect(moving.home(for: .homeDirectory.appending(path: "Developer/Ehki/build/Ehki.app")) == nil)
    }

    @Test func itMovesAndForgetsWhereItCameFrom() throws {
        try check {
            let new = try app("Downloads", build: 5)
            #expect(setxattr(new.path, "com.apple.quarantine", "0083;0;Safari;", 14, 0, 0) == 0)
            let home = try #require(moving.home(for: new))
            #expect(moving.move(new, to: home))
            #expect(build(home) == "5")
            #expect(getxattr(home.path, "com.apple.quarantine", nil, 0, 0, 0) == -1)
            #expect(build(new) == "5")
        }
    }

    @Test(arguments: [(4, "5"), (5, "5"), (6, "6")])
    func anOlderCopyIsReplacedAndANewerOneStays(installed: Int, result: String) throws {
        try check {
            let home = try app("Applications", build: installed)
            #expect(moving.move(try app("Downloads", build: 5), to: home))
            #expect(build(home) == result)
        }
    }

    @Test func anotherAppWithTheSameNameIsNotTouched() throws {
        try check {
            let home = try app("Applications", build: 1, id: "someone.else")
            #expect(!moving.move(try app("Downloads", build: 5), to: home))
            #expect(build(home) == "1")
        }
    }
}
