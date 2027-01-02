import AppKit

struct Moving {
    var applications = URL(filePath: "/Applications")
    var passing = [URL.downloadsDirectory, .desktopDirectory, URL(filePath: "/Volumes")]

    func home(for app: URL) -> URL? {
        let path = app.resolvingSymlinksInPath().path
        let isPassing = path.contains("/AppTranslocation/") || passing.contains { path.hasPrefix($0.resolvingSymlinksInPath().path + "/") }
        return isPassing ? applications.appending(path: "Ehki.app") : nil
    }

    func move(_ app: URL, to home: URL) -> Bool {
        let files = FileManager.default
        if files.fileExists(atPath: home.path) {
            guard let old = Self.version(of: home), let new = Self.version(of: app), old.id == new.id else { return false }
            if old.build >= new.build { return true }
        }
        let copy = home.deletingLastPathComponent().appending(path: ".Ehki-\(UUID().uuidString).app")
        defer { try? files.removeItem(at: copy) }
        do {
            guard try Self.run("/usr/bin/ditto", app.path, copy.path) else { return false }
            guard try Self.run("/usr/bin/xattr", "-dr", "com.apple.quarantine", copy.path) else { return false }
            if files.fileExists(atPath: home.path) {
                _ = try files.replaceItemAt(home, withItemAt: copy)
            } else {
                try files.moveItem(at: copy, to: home)
            }
            return true
        } catch {
            return false
        }
    }

    @MainActor
    func start() async -> Bool {
        let app = Bundle.main.bundleURL
        guard let home = home(for: app), await Task.detached(operation: { self.move(app, to: home) }).value else { return false }
        return (try? Reopening.process(after: getpid(), app: home).run()) != nil
    }

    private static func run(_ tool: String, _ arguments: String...) throws -> Bool {
        let process = Process()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    private static func version(of app: URL) -> (id: String, build: Int)? {
        let info = NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))
        guard let id = info?["CFBundleIdentifier"] as? String, let build = (info?["CFBundleVersion"] as? String).flatMap(Int.init) else { return nil }
        return (id, build)
    }
}
