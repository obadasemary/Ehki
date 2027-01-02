import CTinyASR
import EhkiCore
import Foundation

public final class TinyASRStream: LiveListening, @unchecked Sendable {
    private struct Piece: Decodable {
        let text: String
        let join: Bool?
    }

    private let queue = DispatchQueue(label: "ehki.tinyasr.live", qos: .userInitiated)
    private let models: URL
    private var model: OpaquePointer?
    private var loaded: String?
    private var file: OpaquePointer?
    private var text = ""

    public init(models: URL) {
        self.models = models
    }

    deinit {
        tinyasr_file_free(file)
        tinyasr_free(model)
    }

    public func begin(_ language: SpokenLanguage) async throws {
        let code = language == .english ? "en" : "ar"
        try await run { [self] in
            close()
            try load(code)
            text = ""
            var error = [CChar](repeating: 0, count: 1024)
            file = tinyasr_file_new(model, code, 4, &error, error.count)
            guard file != nil else { throw EngineError.cannotLoad(Self.message(error)) }
        }
    }

    public func push(_ samples: [Float]) {
        queue.async { [self] in
            guard let file else { return }
            samples.withUnsafeBufferPointer { tinyasr_file_push(file, $0.baseAddress, $0.count) }
            drain()
        }
    }

    public func finish() async throws -> String {
        try await run { [self] in
            guard let file else { return "" }
            tinyasr_file_finish(file)
            drain()
            close()
            defer { text = "" }
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    public func drop() async {
        try? await run { [self] in
            close()
            text = ""
        }
    }

    public func unload() async {
        try? await run { [self] in release() }
    }

    private func run<Result: Sendable>(_ work: @escaping @Sendable () throws -> Result) async throws -> Result {
        try await withCheckedThrowingContinuation { answer in
            queue.async { answer.resume(with: Swift.Result { try work() }) }
        }
    }

    private func load(_ code: String) throws {
        guard loaded != code else { return }
        release()
        var error = [CChar](repeating: 0, count: 1024)
        let name = code == "ar" ? "ar.tzf" : "en-ru-uk.tzf"
        guard let found = tinyasr_load_file(path(name), path("silero_vad.onnx"), &error, error.count) else {
            throw EngineError.cannotLoad(Self.message(error))
        }
        guard tinyasr_set_para_file(found, path("tinypar.tpar"), &error, error.count) == 1 else {
            tinyasr_free(found)
            throw EngineError.cannotLoad(Self.message(error))
        }
        tinyasr_set_threads(found, Self.fastCores)
        model = found
        loaded = code
    }

    private func path(_ name: String) -> String { models.appending(path: name).path }

    private func close() {
        guard let file else { return }
        tinyasr_file_free(file)
        self.file = nil
        malloc_zone_pressure_relief(nil, 0)
    }

    private func release() {
        close()
        tinyasr_free(model)
        model = nil
        loaded = nil
        malloc_zone_pressure_relief(nil, 0)
    }

    private func drain() {
        while let json = tinyasr_file_next(file) {
            guard let pieces = try? JSONDecoder().decode([Piece].self, from: Data(bytes: json, count: strlen(json))) else { continue }
            for piece in pieces {
                if !text.isEmpty, piece.join != true, text.last != "\n" { text += " " }
                text += piece.text
            }
        }
    }

    private static let fastCores: UInt32 = {
        var cores: Int32 = 1
        var size = MemoryLayout<Int32>.size
        sysctlbyname("hw.perflevel0.physicalcpu", &cores, &size, nil, 0)
        return UInt32(max(cores, 1))
    }()

    private static func message(_ buffer: [CChar]) -> String {
        String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}
