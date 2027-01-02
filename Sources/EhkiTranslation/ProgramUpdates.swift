import EhkiCore
import Foundation

public struct ProgramVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    private let parts: [Int]

    public init?(_ text: String) {
        guard let match = text.firstMatch(of: /[0-9]+(?:\.[0-9]+)+/) else { return nil }
        parts = match.output.split(separator: ".").compactMap { Int($0) }
    }

    public var description: String { parts.map(String.init).joined(separator: ".") }

    public static func < (one: Self, other: Self) -> Bool {
        for index in 0..<max(one.parts.count, other.parts.count) {
            let (left, right) = (one.parts.indices.contains(index) ? one.parts[index] : 0, other.parts.indices.contains(index) ? other.parts[index] : 0)
            if left != right { return left < right }
        }
        return false
    }

    public static func == (one: Self, other: Self) -> Bool { !(one < other) && !(other < one) }
    public func hash(into hasher: inout Hasher) { hasher.combine(Array(parts.reversed().drop { $0 == 0 })) }
}

public enum ProgramOwner: Equatable, Sendable {
    case itself
    case homebrew(program: URL, cask: String)
    case npm(program: URL, prefix: URL)
    case claudeApp
    case unknown
}

public struct InstalledProgram: Equatable, Sendable {
    public let program: URL
    public let version: ProgramVersion
    public let owner: ProgramOwner

    public init(program: URL, version: ProgramVersion, owner: ProgramOwner) {
        self.program = program
        self.version = version
        self.owner = owner
    }
}

public enum ProgramUpdateProblem: Error, Equatable, Sendable {
    case offline
    case failed
}

public protocol ProgramUpdating: Sendable {
    func installed() async throws -> InstalledProgram
    func newestPage(for program: InstalledProgram) -> URL
    func newest(for program: InstalledProgram) async throws -> ProgramVersion
    func command(for program: InstalledProgram) -> String?
    func update(_ program: InstalledProgram) async throws -> ProgramVersion
}

#if os(macOS)
public struct ProgramKind: Sendable {
    let name: String
    let casks: Set<String>
    let package: String?
    let releases: String
    let quiet: [String: String]
    let hidden: Set<String>
    let owns: @Sendable (_ file: String, _ home: String) -> Bool

    public static let claudeCode = ProgramKind(
        name: "claude", casks: ["claude-code", "claude-code@latest"], package: "@anthropic-ai/claude-code",
        releases: "https://downloads.claude.ai/claude-code-releases/latest", quiet: ["DISABLE_AUTOUPDATER": "1"],
        hidden: ["DISABLE_AUTOUPDATER", "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC"]
    ) { file, home in file.hasPrefix(home + "/.local/share/claude/versions/") }

    public static let antigravity = ProgramKind(
        name: "agy", casks: ["antigravity-cli"], package: nil,
        releases: "https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/darwin_arm64.json",
        quiet: ["AGY_CLI_DISABLE_AUTO_UPDATE": "true"], hidden: ["AGY_CLI_DISABLE_AUTO_UPDATE"]
    ) { file, home in file == home + "/.local/bin/agy" && FileManager.default.isWritableFile(atPath: file) }
}

public struct ProgramAddresses: Sendable {
    public var releases: String?
    public var casks = "https://formulae.brew.sh/api/cask"
    public var packages = "https://registry.npmjs.org"

    public init(releases: String? = nil) { self.releases = releases }
}

public struct ProgramUpdater: ProgramUpdating {
    private struct Release: Decodable { let version: String }

    public static let standardFolder = URL.temporaryDirectory.appending(path: "com.SamuraiStudios.Ehki/updates")

    private let kind: ProgramKind
    private let runner: any ProgramRunner
    private let addresses: ProgramAddresses
    private let folder: ProgramFolder
    private let home: URL
    private let web: Web
    private let limit: Duration

    public init(
        _ kind: ProgramKind, runner: any ProgramRunner = InstalledPrograms(), addresses: ProgramAddresses = ProgramAddresses(),
        folder: URL = Self.standardFolder, home: URL = .homeDirectory, configuration: URLSessionConfiguration = .ephemeral,
        limit: Duration = .seconds(3600)
    ) {
        self.kind = kind
        self.runner = runner
        self.addresses = addresses
        self.folder = ProgramFolder(root: folder.appending(path: kind.name))
        self.home = home.resolvingSymlinksInPath()
        web = Web(configuration)
        self.limit = limit
    }

    public func installed() async throws -> InstalledProgram {
        guard let program = runner.find(kind.name) else { throw ProgramUpdateProblem.failed }
        let answer = try await runner.run(ProgramCall(
            program: program, arguments: ["--version"], folder: folder.empty("work"), environment: kind.quiet, limit: .seconds(20)
        )) { _ in }
        guard answer.status == 0, let version = ProgramVersion(String(decoding: answer.output, as: UTF8.self)) else { throw ProgramUpdateProblem.failed }
        return InstalledProgram(program: program, version: version, owner: owner(of: program))
    }

    public func newestPage(for program: InstalledProgram) -> URL {
        switch program.owner {
        case let .homebrew(_, cask): URL(string: "\(addresses.casks)/\(cask).json")!
        case .npm: URL(string: "\(addresses.packages)/\(kind.package ?? "")/latest")!
        case .itself, .claudeApp, .unknown: URL(string: addresses.releases ?? kind.releases)!
        }
    }

    public func newest(for program: InstalledProgram) async throws -> ProgramVersion {
        do {
            let (status, data) = try await web.get(newestPage(for: program))
            let text = (try? JSONDecoder().decode(Release.self, from: data))?.version ?? String(decoding: data.prefix(64), as: UTF8.self)
            guard status == 200, text.wholeMatch(of: /\s*[0-9]+(?:\.[0-9]+)+(?:,[0-9A-Za-z._-]+)?\s*/) != nil, let version = ProgramVersion(text) else {
                throw ProgramUpdateProblem.failed
            }
            return version
        } catch let error as URLError where error.code != .cancelled {
            throw error.isOffline ? ProgramUpdateProblem.offline : .failed
        }
    }

    public func command(for program: InstalledProgram) -> String? {
        steps(for: program).map { ([$0.program.lastPathComponent] + $0.arguments).joined(separator: " ") }
    }

    public func update(_ program: InstalledProgram) async throws -> ProgramVersion {
        guard let steps = steps(for: program) else { throw ProgramUpdateProblem.failed }
        let (status, said) = try await run(steps.program, steps.arguments)
        let now = try? await installed().version
        if let now, now > program.version { return now }
        guard status == 0, let now else { throw ProgramText.problem(said) == .offline ? ProgramUpdateProblem.offline : .failed }
        return now
    }

    private func run(_ program: URL, _ arguments: [String]) async throws -> (status: Int32, said: String) {
        do {
            let place = try folder.empty("update")
            let said = place.appending(path: "said.txt")
            let status = try await runner.run(ProgramCall(
                program: URL(filePath: "/bin/sh"), arguments: ["-c", #"exec "$@" >"$0" 2>&1 </dev/null"#, said.path, program.path] + arguments,
                folder: place,
                environment: [
                    "PATH": program.deletingLastPathComponent().path + ":/usr/bin:/bin:/usr/sbin:/sbin", "SUDO_ASKPASS": "/usr/bin/false",
                ],
                hidden: kind.hidden, limit: limit
            )) { _ in }.status
            return (status, String(decoding: (try? Data(contentsOf: said)) ?? Data(), as: UTF8.self))
        } catch is TranslationProblem {
            throw ProgramUpdateProblem.failed
        }
    }

    private func steps(for program: InstalledProgram) -> (program: URL, arguments: [String])? {
        switch program.owner {
        case .itself: (program.program, ["update"])
        case let .homebrew(brew, cask): (brew, ["upgrade", "--cask", cask])
        case let .npm(npm, prefix):
            kind.package.map { (npm, ["install", "-g", "--prefix", prefix.path, "--allow-scripts=\($0)", "\($0)@latest"]) }
        case .claudeApp, .unknown: nil
        }
    }

    func owner(of program: URL) -> ProgramOwner {
        let file = program.resolvingSymlinksInPath()
        if file.path.hasPrefix(home.path + "/Library/Application Support/Claude/") { return .claudeApp }
        if kind.owns(file.path, home.path) { return .itself }
        let parts = file.pathComponents
        if let index = parts.firstIndex(of: "Caskroom"), parts.indices.contains(index + 1), kind.casks.contains(parts[index + 1]) {
            let brew = URL(filePath: parts[..<index].joined(separator: "/")).appending(path: "bin/brew").standardizedFileURL
            return canRun(brew) ? .homebrew(program: brew, cask: parts[index + 1]) : .unknown
        }
        if let package = kind.package, let found = file.path.range(of: "/lib/node_modules/\(package)/"),
           !file.path[..<found.lowerBound].contains("/node_modules/") {
            let prefix = URL(filePath: String(file.path[..<found.lowerBound]))
            let npm = prefix.appending(path: "bin/npm")
            let isOurs = FileManager.default.isWritableFile(atPath: prefix.appending(path: "lib/node_modules").path)
            return canRun(npm) && isOurs ? .npm(program: npm, prefix: prefix) : .unknown
        }
        return .unknown
    }

    private func canRun(_ file: URL) -> Bool { FileManager.default.isExecutableFile(atPath: file.path) }
}
#endif
