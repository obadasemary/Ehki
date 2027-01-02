#if DEBUG && targetEnvironment(simulator)
import EhkiCore
import Foundation

enum DemoCohere {
    static let running: Set<String> = ["running", "checking", "full", "lost"]

    static func fill(_ place: inout PhonePlace, _ state: String) {
        let bytes = ModelPackage.cohere.bytes
        let models = place.folder.appending(path: "Models", directoryHint: .isDirectory)
        let file = ModelStore(folder: models).location(of: ModelPackage.cohere.files[0], in: .cohere)
        switch state {
        case "paused", "running", "lost": hollow(file.appendingPathExtension("part"), bytes * 41 / 100)
        case "checking": hollow(file.appendingPathExtension("part"), bytes)
        case "installed", "chosen": hollow(file, bytes)
        default: break
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [state == "lost" ? Lost.self : Endless.self]
        let isFull = state == "full"
        place.makeStore = { ModelStore(folder: $0, configuration: configuration, freeSpace: { _ in isFull ? 0 : 100_000_000_000 }) }
        place.canRunCohere = { true }
    }

    private static func hollow(_ file: URL, _ bytes: Int64) {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: file.path, contents: nil)
        guard let handle = try? FileHandle(forWritingTo: file) else { return }
        try? handle.truncate(atOffset: UInt64(bytes))
        try? handle.close()
    }

    private class Endless: URLProtocol {
        override class func canInit(with _: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {}
        override func stopLoading() {}
    }

    private final class Lost: Endless {
        override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost)) }
    }
}
#endif
