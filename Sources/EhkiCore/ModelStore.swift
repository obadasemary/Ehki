import CryptoKit
import Foundation

public struct ModelFile: Equatable, Sendable {
    public let name: String
    public let url: URL
    public let bytes: Int64
    public let sha256: String

    public init(name: String, url: URL, bytes: Int64, sha256: String) {
        self.name = name
        self.url = url
        self.bytes = bytes
        self.sha256 = sha256
    }
}

public struct ModelPackage: Equatable, Sendable {
    public let folder: String
    public let files: [ModelFile]
    public let firstFiles: [ModelFile]
    public var bytes: Int64 { files.reduce(0) { $0 + $1.bytes } }

    public init(folder: String, files: [ModelFile], firstFiles: [ModelFile]? = nil) {
        self.folder = folder
        self.files = files
        self.firstFiles = firstFiles ?? files
    }

    public static let qwenCleo: ModelPackage = {
        let base = URL(string: "https://huggingface.co/bluewake-labs/QwenCleo-ASR-GGUF/resolve/ae122c749fd0960dba2eb13ce5e86b567791bf89/")!
        return ModelPackage(folder: "QwenCleo", files: [
            ModelFile(
                name: "mmproj-qwencleo-asr-f16.gguf", url: base.appending(path: "mmproj-qwencleo-asr-f16.gguf"), bytes: 641_773_888,
                sha256: "0e6c7fc08901ea3a6deb7892b9a2bde2a17f5a087b982f6d4e68e507a8b09a22"
            ),
            ModelFile(
                name: "qwencleo-asr-q8_0.gguf", url: base.appending(path: "qwencleo-asr-q8_0.gguf"), bytes: 1_834_422_272,
                sha256: "688edc534393359c220da73f5e8e68b303e9df33ab1bd27e1c7d52b99e2a993a"
            ),
        ])
    }()

    public static let cohere = ModelPackage(folder: "Cohere", files: [
        ModelFile(
            name: "cohere-transcribe-2.0-Q8_0.gguf",
            url: URL(string: "https://huggingface.co/handy-computer/cohere-transcribe-2.0-gguf/resolve/c5ee570b152bafdede71a08da15a10526d889209/cohere-transcribe-2.0-Q8_0.gguf")!,
            bytes: 2_352_361_856,
            sha256: "5541edf296d1c2eac72aa299d653ad750dc1161c8986e1a3df560c3f1507d9ca"
        ),
    ])

    public static let gemma = ModelPackage(folder: "Gemma", files: [
        ModelFile(
            name: "gemma-4-12b-it-qat-q4_0.gguf",
            url: URL(string: "https://huggingface.co/google/gemma-4-12B-it-qat-q4_0-gguf/resolve/29d097773436b69ff9feafd636ab4cf873786537/gemma-4-12b-it-qat-q4_0.gguf")!,
            bytes: 6_975_879_296,
            sha256: "93567e57a8fe10b23569b9d9ec38cd005deedf71e29477c421a4b83f418a538b"
        ),
    ])
}

extension Listener {
    public var package: ModelPackage? {
        switch self {
        case .tinyASR: nil
        case .qwenCleo: .qwenCleo
        case .cohere: .cohere
        }
    }
}

public enum ModelState: Sendable {
    case absent
    case outdated
    case current
}

public enum ModelStoreError: Error, Equatable {
    case notEnoughSpace(needed: Int64)
    case badChecksum
    case badResponse(Int)
}

public actor ModelStore {
    public nonisolated let folder: URL
    private let freeSpace: @Sendable (URL) -> Int64
    private let configuration: URLSessionConfiguration

    public init(
        folder: URL,
        configuration: URLSessionConfiguration = .ephemeral,
        freeSpace: @escaping @Sendable (URL) -> Int64 = ModelStore.diskSpace
    ) {
        self.folder = folder
        self.configuration = configuration
        self.freeSpace = freeSpace
    }

    public nonisolated func keepOutOfBackups() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var folder = folder
        try folder.setResourceValues(values)
    }

    public nonisolated func location(of file: ModelFile, in package: ModelPackage) -> URL {
        home(of: package).appending(path: file.name)
    }

    public nonisolated func state(of package: ModelPackage) -> ModelState {
        let home = home(of: package)
        let checked = checkedFiles(of: package, in: home)
        guard package.files.allSatisfy({ checked[$0.name]?.bytes == Self.size(of: home.appending(path: $0.name)) }) else { return .absent }
        return package.files.allSatisfy { checked[$0.name]?.sha256 == $0.sha256 } ? .current : .outdated
    }

    public nonisolated func isInstalled(_ package: ModelPackage) -> Bool { state(of: package) != .absent }

    public nonisolated func downloadedPart(of package: ModelPackage) -> Double { part(of: package, in: home(of: package)) }

    public nonisolated func updatePart(of package: ModelPackage) -> Double? {
        state(of: package) == .outdated ? part(of: package, in: nextHome(of: package)) : nil
    }

    public func install(_ package: ModelPackage, progress: @escaping @Sendable (Double) -> Void) async throws {
        let home = home(of: package)
        switch state(of: package) {
        case .current: progress(1)
        case .absent: try await fetch(package, into: home, progress: progress)
        case .outdated:
            let next = nextHome(of: package)
            try prepare(next, for: package, from: home)
            try await fetch(package, into: next, progress: progress)
            try Task.checkCancellation()
            guard renamex_np(next.path, home.path, UInt32(RENAME_SWAP)) == 0 else { throw CocoaError(.fileWriteUnknown) }
        }
        settle(package)
    }

    public func settle(_ package: ModelPackage) {
        let state = state(of: package)
        guard state != .absent else { return }
        let home = home(of: package)
        let saved = CheckedFiles(in: home)
        if package.files.contains(where: { saved[$0.name] == nil }) { try? checkedFiles(of: package, in: home).save(in: home) }
        for folder in otherHomes(of: package) where state == .current || folder.lastPathComponent != nextHome(of: package).lastPathComponent {
            try? FileManager.default.removeItem(at: folder)
        }
    }

    public func remove(_ package: ModelPackage) throws {
        for folder in [home(of: package)] + otherHomes(of: package) where FileManager.default.fileExists(atPath: folder.path) {
            try FileManager.default.removeItem(at: folder)
        }
    }

    private nonisolated func home(of package: ModelPackage) -> URL { folder.appending(path: package.folder) }

    private nonisolated func checkedFiles(of package: ModelPackage, in home: URL) -> CheckedFiles {
        var checked = CheckedFiles(in: home)
        for file in package.firstFiles where checked[file.name] == nil && Self.size(of: home.appending(path: file.name)) == file.bytes {
            checked[file.name] = .init(file)
        }
        return checked
    }

    private nonisolated func nextHome(of package: ModelPackage) -> URL {
        let pins = SHA256.hash(data: Data(package.files.map(\.sha256).joined().utf8)).prefix(6).map { String(format: "%02x", $0) }.joined()
        return folder.appending(path: package.folder + Self.nextMark + pins)
    }

    private nonisolated func otherHomes(of package: ModelPackage) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0.hasPrefix(package.folder + Self.nextMark) }.map { folder.appending(path: $0) }
    }

    private nonisolated func part(of package: ModelPackage, in home: URL) -> Double {
        let have = package.files.reduce(Int64(0)) { have, file in
            let place = home.appending(path: file.name)
            return have + max(Self.size(of: place), Self.size(of: Self.part(of: place)))
        }
        return min(1, Double(have) / Double(package.bytes))
    }

    private func prepare(_ next: URL, for package: ModelPackage, from home: URL) throws {
        let files = FileManager.default
        try files.createDirectory(at: next, withIntermediateDirectories: true)
        let old = checkedFiles(of: package, in: home)
        var checked = CheckedFiles(in: next)
        for file in package.files where old[file.name]?.sha256 == file.sha256 && checked[file.name] == nil {
            let place = next.appending(path: file.name)
            try? files.removeItem(at: place)
            try files.copyItem(at: home.appending(path: file.name), to: place)
            checked[file.name] = .init(file)
        }
        try checked.save(in: next)
    }

    private func fetch(_ package: ModelPackage, into home: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        let files = FileManager.default
        try files.createDirectory(at: home, withIntermediateDirectories: true)
        var checked = checkedFiles(of: package, in: home)
        let missing = package.files.filter { file in
            Self.size(of: home.appending(path: file.name)) != file.bytes || checked[file.name]?.sha256 != file.sha256
        }
        for file in missing {
            let part = Self.part(of: home.appending(path: file.name))
            let started = checked[part.lastPathComponent]?.sha256 ?? package.firstFiles.first { $0.name == file.name }?.sha256
            guard started != file.sha256 else { continue }
            try? files.removeItem(at: part)
        }
        let needed = missing.reduce(Int64(0)) { $0 + $1.bytes - Self.size(of: Self.part(of: home.appending(path: $1.name))) }
        guard freeSpace(folder) > needed + 1_000_000_000 else { throw ModelStoreError.notEnoughSpace(needed: needed) }
        var finished = package.bytes - missing.reduce(Int64(0)) { $0 + $1.bytes }
        for file in missing {
            let done = finished
            let final = home.appending(path: file.name)
            let part = Self.part(of: final)
            checked[part.lastPathComponent] = .init(file)
            try checked.save(in: home)
            try await download(file, to: part) { progress(Double(done + $0) / Double(package.bytes)) }
            let isRight = try await Self.checksum(of: part) == file.sha256
            checked[part.lastPathComponent] = nil
            guard isRight else {
                try files.removeItem(at: part)
                try checked.save(in: home)
                throw ModelStoreError.badChecksum
            }
            try? files.removeItem(at: final)
            try files.moveItem(at: part, to: final)
            checked[file.name] = .init(file)
            try checked.save(in: home)
            finished += file.bytes
        }
        progress(1)
    }

    private static let nextMark = ".next-"

    private static func part(of file: URL) -> URL { file.appendingPathExtension("part") }

    private func download(_ file: ModelFile, to part: URL, progress: @escaping @Sendable (Int64) -> Void) async throws {
        if !FileManager.default.fileExists(atPath: part.path) {
            FileManager.default.createFile(atPath: part.path, contents: nil)
        }
        var have = Self.size(of: part)
        if have > file.bytes {
            try FileManager.default.removeItem(at: part)
            FileManager.default.createFile(atPath: part.path, contents: nil)
            have = 0
        }
        guard have < file.bytes else { return }
        var request = URLRequest(url: file.url)
        if have > 0 { request.setValue("bytes=\(have)-", forHTTPHeaderField: "Range") }
        let writer = try PartWriter(part: part, offset: have, limit: file.bytes, progress: progress)
        let session = URLSession(configuration: configuration, delegate: writer, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let task = session.dataTask(with: request)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                writer.start(continuation)
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    private static func size(of url: URL) -> Int64 {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
    }

    @concurrent
    private static func checksum(of url: URL) async throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        while let block = try autoreleasepool(invoking: { try handle.read(upToCount: 4_194_304) }), !block.isEmpty {
            try Task.checkCancellation()
            hash.update(data: block)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public static let diskSpace: @Sendable (URL) -> Int64 = { url in
        (try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? 0
    }
}

private struct CheckedFiles {
    struct File: Codable {
        let bytes: Int64
        let sha256: String

        init(_ file: ModelFile) {
            bytes = file.bytes
            sha256 = file.sha256
        }
    }

    private static let name = "checked.json"
    private var files: [String: File]

    init(in home: URL) {
        files = (try? JSONDecoder().decode([String: File].self, from: Data(contentsOf: home.appending(path: Self.name)))) ?? [:]
    }

    subscript(name: String) -> File? {
        get { files[name] }
        set { files[name] = newValue }
    }

    func save(in home: URL) throws {
        let place = home.appending(path: Self.name)
        guard !files.isEmpty else {
            try? FileManager.default.removeItem(at: place)
            return
        }
        try JSONEncoder().encode(files).write(to: place, options: .atomic)
    }
}

private final class PartWriter: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let handle: FileHandle
    private let limit: Int64
    private let progress: @Sendable (Int64) -> Void
    private var written: Int64
    private var reported: Int64
    private var failure: Error?
    private var continuation: CheckedContinuation<Void, Error>?

    init(part: URL, offset: Int64, limit: Int64, progress: @escaping @Sendable (Int64) -> Void) throws {
        handle = try FileHandle(forWritingTo: part)
        try handle.seek(toOffset: UInt64(offset))
        written = offset
        reported = offset
        self.limit = limit
        self.progress = progress
    }

    func start(_ continuation: CheckedContinuation<Void, Error>) {
        self.continuation = continuation
    }

    func urlSession(_: URLSession, dataTask _: URLSessionDataTask, didReceive response: URLResponse) async -> URLSession.ResponseDisposition {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        do {
            switch status {
            case 206: break
            case 200:
                try handle.truncate(atOffset: 0)
                written = 0
                reported = 0
            default: throw ModelStoreError.badResponse(status)
            }
            return .allow
        } catch {
            failure = error
            return .cancel
        }
    }

    func urlSession(_: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        do {
            guard written + Int64(data.count) <= limit else { throw ModelStoreError.badChecksum }
            try handle.write(contentsOf: data)
            written += Int64(data.count)
            guard written - reported > 4_000_000 || written == limit else { return }
            reported = written
            progress(written)
        } catch {
            failure = error
            dataTask.cancel()
        }
    }

    func urlSession(_: URLSession, task _: URLSessionTask, didCompleteWithError error: Error?) {
        try? handle.close()
        if let error = failure ?? error {
            continuation?.resume(throwing: error)
        } else {
            continuation?.resume()
        }
        continuation = nil
    }
}
