import EhkiCore
@testable import EhkiTranslation
import Foundation
import Testing

final class ProgramUpdatesTests {
    private let root = URL.temporaryDirectory.resolvingSymlinksInPath().appending(path: "ehki-tests-" + UUID().uuidString)
    private let server = FakeServer()
    private var home: URL { root.appending(path: "home") }
    private var bin: URL { home.appending(path: ".local/bin") }

    deinit { try? FileManager.default.removeItem(at: root) }

    private func write(_ script: String, to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\n\(script)\n".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    }

    private func link(_ name: String, in folder: URL, to file: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: folder.appending(path: name), withDestinationURL: file)
    }

    private func program(updating: String = "echo 2.2.0 > \"$STORE\"") -> String {
        """
        STORE="\(root.path)/version"
        echo "$(basename "$0") $*" >> "\(root.path)/calls"
        [ -f "$STORE" ] || echo 2.1.9 > "$STORE"
        case "$1" in
        --version) echo "$(cat "$STORE") (Claude Code)" ;;
        *) \(updating) ;;
        esac
        """
    }

    private func updater(_ kind: ProgramKind = .claudeCode, folders: [URL]? = nil, limit: Duration = .seconds(20)) -> ProgramUpdater {
        var addresses = ProgramAddresses(releases: "https://\(server.host)/releases/latest")
        addresses.casks = "https://\(server.host)/cask"
        addresses.packages = "https://\(server.host)/npm"
        return ProgramUpdater(
            kind, runner: InstalledPrograms(folders: folders ?? [bin], grace: .milliseconds(200)), addresses: addresses,
            folder: root.appending(path: "work"), home: home, configuration: server.configuration, limit: limit
        )
    }

    private var calls: [String] {
        ((try? String(contentsOf: root.appending(path: "calls"), encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
    }

    private func installNative(updating: String = "echo 2.2.0 > \"$STORE\"") throws {
        let file = home.appending(path: ".local/share/claude/versions/2.1.9")
        try write(program(updating: updating), to: file)
        try link("claude", in: bin, to: file)
    }

    @Test(arguments: [("2.1.9", "2.1.10"), ("2.1", "2.1.1"), ("1.9.9", "2.0"), ("2.1.358 (Claude Code)", "2.1.359")])
    func versionsAreComparedAsNumbers(older: String, newer: String) throws {
        let (old, new) = try (#require(ProgramVersion(older)), #require(ProgramVersion(newer)))
        #expect(old < new && !(new < old) && old != new)
    }

    @Test func versionsWithoutNumbersAreNotVersions() {
        #expect(ProgramVersion("2.1.0") == ProgramVersion("2.1"))
        #expect(ProgramVersion("latest") == nil && ProgramVersion("7") == nil)
    }

    @Test func claudeCodeUpdatesItselfWhenItsOwnInstallerPutItThere() async throws {
        try installNative()
        server.on("/releases/latest", Reply(body: "2.2.0\n"))
        let updater = updater()
        let found = try await updater.installed()
        #expect(found.version == ProgramVersion("2.1.9") && found.owner == .itself)
        #expect(try await updater.newest(for: found) == ProgramVersion("2.2.0"))
        #expect(updater.command(for: found) == "claude update")
        #expect(try await updater.update(found) == ProgramVersion("2.2.0"))
        #expect(calls == ["claude --version", "claude update", "claude --version"])
    }

    @Test func askingForTheNewestVersionSaysNothingAboutThePerson() async throws {
        try installNative()
        server.on("/releases/latest", Reply(body: "2.2.0"))
        let updater = updater()
        _ = try await updater.newest(for: updater.installed())
        let asked = try #require(server.all.first)
        #expect(server.all.count == 1 && asked.method == "GET" && asked.body.isEmpty)
        #expect(asked.headers == ["Accept": "application/json", "User-Agent": "Ehki"])
    }

    @Test func homebrewUpdatesWhatHomebrewInstalled() async throws {
        let brew = root.appending(path: "brew")
        let file = brew.appending(path: "Caskroom/claude-code/2.1.9/claude")
        try write(program(), to: file)
        try link("claude", in: brew.appending(path: "bin"), to: file)
        try write(program(), to: brew.appending(path: "bin/brew"))
        server.on("/cask/claude-code.json", .json(["version": "2.2.0"]))
        let updater = updater(folders: [brew.appending(path: "bin")])
        let found = try await updater.installed()
        #expect(found.owner == .homebrew(program: brew.appending(path: "bin/brew"), cask: "claude-code"))
        #expect(try await updater.newest(for: found) == ProgramVersion("2.2.0"))
        #expect(try await updater.update(found) == ProgramVersion("2.2.0"))
        #expect(calls[1] == "brew upgrade --cask claude-code")
    }

    @Test func npmUpdatesWhatNpmInstalled() async throws {
        let prefix = root.appending(path: "npm")
        let file = prefix.appending(path: "lib/node_modules/@anthropic-ai/claude-code/bin/claude.exe")
        try write(program(), to: file)
        try link("claude", in: prefix.appending(path: "bin"), to: file)
        try write(program(), to: prefix.appending(path: "bin/npm"))
        server.on("/npm/@anthropic-ai/claude-code/latest", .json(["version": "2.2.0", "name": "x"]))
        let updater = updater(folders: [prefix.appending(path: "bin")])
        let found = try await updater.installed()
        #expect(found.owner == .npm(program: prefix.appending(path: "bin/npm"), prefix: prefix))
        #expect(try await updater.newest(for: found) == ProgramVersion("2.2.0"))
        #expect(try await updater.update(found) == ProgramVersion("2.2.0"))
        #expect(calls[1] == "npm install -g --prefix \(prefix.path) --allow-scripts=@anthropic-ai/claude-code @anthropic-ai/claude-code@latest")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: prefix.appending(path: "lib/node_modules").path)
        #expect(try await updater.installed().owner == .unknown)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: prefix.appending(path: "lib/node_modules").path)
    }

    @Test func aCopyOfTheClaudeAppIsLeftToTheClaudeApp() async throws {
        let file = home.appending(path: "Library/Application Support/Claude/claude-code/2.1.9/claude.app/Contents/MacOS/claude")
        try write(program(), to: file)
        try link("claude", in: bin, to: file)
        let updater = updater()
        let found = try await updater.installed()
        #expect(found.owner == .claudeApp && updater.command(for: found) == nil)
        await #expect(throws: ProgramUpdateProblem.failed) { try await updater.update(found) }
        #expect(calls == ["claude --version"])
    }

    @Test func aCopyOfUnknownOriginIsNeverTouched() async throws {
        try write(program(), to: bin.appending(path: "claude"))
        let updater = updater()
        let found = try await updater.installed()
        #expect(found.owner == .unknown && updater.command(for: found) == nil)
    }

    @Test func antigravityUpdatesItself() async throws {
        try write(program(), to: bin.appending(path: "agy"))
        server.on("/releases/latest", .json(["version": "2.2.0", "url": "https://x.invalid/a", "sha512": "00"]))
        let updater = updater(.antigravity)
        let found = try await updater.installed()
        #expect(found.owner == .itself)
        #expect(try await updater.newest(for: found) == ProgramVersion("2.2.0"))
        #expect(try await updater.update(found) == ProgramVersion("2.2.0"))
        #expect(calls == ["agy --version", "agy update", "agy --version"])
    }

    @Test func theUpdaterMayUpdateAndOutlivesEhkiButNeverAsksForAPassword() async throws {
        let check = #"echo "${DISABLE_AUTOUPDATER-none} $SUDO_ASKPASS $(cat | wc -c | tr -d ' ')" > "$STORE.said"; echo spoken; echo 2.2.0 > "$STORE""#
        try installNative(updating: check)
        setenv("DISABLE_AUTOUPDATER", "1", 1)
        defer { unsetenv("DISABLE_AUTOUPDATER") }
        let updater = updater()
        _ = try await updater.update(updater.installed())
        #expect(try String(contentsOf: root.appending(path: "version.said"), encoding: .utf8) == "none /usr/bin/false 0\n")
        #expect(try String(contentsOf: root.appending(path: "work/claude/update/said.txt"), encoding: .utf8) == "spoken\n")
    }

    @Test(arguments: [
        ("echo 'getaddrinfo ENOTFOUND downloads' >&2; exit 1", ProgramUpdateProblem.offline), ("echo 'EACCES' >&2; exit 1", .failed),
        ("rm \"$STORE\"; echo broken > \"$STORE\"", .failed), ("sleep 30", .failed),
    ])
    func aFailedUpdateIsNeverCalledASuccess(script: String, problem: ProgramUpdateProblem) async throws {
        try installNative(updating: script)
        let updater = updater(limit: .milliseconds(700))
        let found = try await updater.installed()
        await #expect(throws: problem) { try await updater.update(found) }
    }

    @Test func anUpdaterWithNothingNewerChangesNothing() async throws {
        try installNative(updating: "echo up to date")
        let updater = updater()
        #expect(try await updater.update(updater.installed()) == ProgramVersion("2.1.9"))
    }

    @Test func aStrangeAnswerIsNotAVersion() async throws {
        try installNative()
        let updater = updater()
        let found = try await updater.installed()
        for reply in [Reply(body: "<html>2.2.0</html>"), Reply(status: 500, body: "2.2.0"), Reply(body: "")] {
            server.on("/releases/latest", reply)
            await #expect(throws: ProgramUpdateProblem.failed) { try await updater.newest(for: found) }
        }
        server.on("/releases/latest", Reply(failure: .notConnectedToInternet))
        await #expect(throws: ProgramUpdateProblem.offline) { try await updater.newest(for: found) }
        server.on("/releases/latest", .json(["version": "2.2.0,6098544143237120"]))
        #expect(try await updater.newest(for: found) == ProgramVersion("2.2.0"))
    }
}
