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
    public var bytes: Int64 { files.reduce(0) { $0 + $1.bytes } }

    public init(folder: String, files: [ModelFile]) {
        self.folder = folder
        self.files = files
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

    public nonisolated func location(of file: ModelFile, in package: ModelPackage) -> URL {
        folder.appending(path: package.folder).appending(path: file.name)
    }

    public nonisolated func isInstalled(_ package: ModelPackage) -> Bool {
        package.files.allSatisfy { Self.size(of: location(of: $0, in: package)) == $0.bytes }
    }

    public nonisolated func downloadedPart(of package: ModelPackage) -> Double {
        let have = package.files.reduce(Int64(0)) { $0 + max(Self.size(of: location(of: $1, in: package)), Self.size(of: part(of: $1, in: package))) }
        return min(1, Double(have) / Double(package.bytes))
    }

    public func install(_ package: ModelPackage, progress: @escaping @Sendable (Double) -> Void) async throws {
        try FileManager.default.createDirectory(at: folder.appending(path: package.folder), withIntermediateDirectories: true)
        let missing = package.files.filter { Self.size(of: location(of: $0, in: package)) != $0.bytes }
        let needed = missing.reduce(Int64(0)) { $0 + $1.bytes - Self.size(of: part(of: $1, in: package)) }
        guard freeSpace(folder) > needed + 1_000_000_000 else { throw ModelStoreError.notEnoughSpace(needed: needed) }
        var finished = package.bytes - missing.reduce(Int64(0)) { $0 + $1.bytes }
        for file in missing {
            let done = finished
            let part = part(of: file, in: package)
            try await download(file, to: part) { progress(Double(done + $0) / Double(package.bytes)) }
            guard try await Self.checksum(of: part) == file.sha256 else {
                try FileManager.default.removeItem(at: part)
                throw ModelStoreError.badChecksum
            }
            let final = location(of: file, in: package)
            try? FileManager.default.removeItem(at: final)
            try FileManager.default.moveItem(at: part, to: final)
            finished += file.bytes
        }
        progress(1)
    }

    public func remove(_ package: ModelPackage) throws {
        let folder = folder.appending(path: package.folder)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.removeItem(at: folder)
    }

    private nonisolated func part(of file: ModelFile, in package: ModelPackage) -> URL {
        location(of: file, in: package).appendingPathExtension("part")
    }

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
