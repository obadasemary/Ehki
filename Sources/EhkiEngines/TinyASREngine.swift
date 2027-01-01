import CTinyASR
import Dispatch
import Foundation
import EhkiCore

public enum EngineError: Error, Equatable {
    case cannotLoad(String)
    case modelMissing
    case serverStopped
    case badAnswer
}

public actor TinyASREngine: SpeechEngine {
    private struct Piece: Decodable {
        let text: String
        let join: Bool?
    }

    private final class Handles: @unchecked Sendable {
        var arabic: OpaquePointer?
        var english: OpaquePointer?
        var detector: OpaquePointer?
        deinit {
            tinyasr_free(arabic)
            tinyasr_free(english)
            tinylid_free(detector)
        }
    }

    private let queue = DispatchSerialQueue(label: "ehki.tinyasr", qos: .userInitiated)
    private let models: URL
    private let handles = Handles()

    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    public init(models: URL) {
        self.models = models
    }

    public func prepare() throws {
        _ = try recognizer(for: "ar")
        _ = try detector()
    }

    public func transcribe(_ samples: [Float], language: SpokenLanguage) throws -> String {
        guard !samples.isEmpty else { return "" }
        let code: String
        switch language {
        case .arabic: code = "ar"
        case .english: code = "en"
        case .automatic:
            guard let detected = try detect(samples) else { return "" }
            code = detected
        }
        var error = [CChar](repeating: 0, count: 1024)
        guard let file = tinyasr_file_new(try recognizer(for: code), code, 4, &error, error.count) else {
            throw EngineError.cannotLoad(Self.message(error))
        }
        defer { tinyasr_file_free(file) }
        var text = ""
        func drain() throws {
            while let json = tinyasr_file_next(file) {
                for piece in try JSONDecoder().decode([Piece].self, from: Data(String(cString: json).utf8)) {
                    if !text.isEmpty, piece.join != true, text.last != "\n" { text += " " }
                    text += piece.text
                }
            }
        }
        for start in stride(from: 0, to: samples.count, by: Audio.sampleRate) {
            let end = min(start + Audio.sampleRate, samples.count)
            samples[start..<end].withUnsafeBufferPointer { tinyasr_file_push(file, $0.baseAddress, $0.count) }
            try drain()
        }
        tinyasr_file_finish(file)
        try drain()
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func detect(_ samples: [Float]) throws -> String? {
        var code = [CChar](repeating: 0, count: 32)
        let count = min(samples.count, Audio.sampleRate * 60)
        let found = tinylid_detect(try detector(), samples, count, "ar,en", &code, code.count, nil)
        return found == 1 ? Self.message(code) : nil
    }

    private func recognizer(for code: String) throws -> OpaquePointer {
        if let loaded = code == "ar" ? handles.arabic : handles.english { return loaded }
        var error = [CChar](repeating: 0, count: 1024)
        let file = models.appending(path: code == "ar" ? "ar.tzf" : "en-ru-uk.tzf").path
        let vad = models.appending(path: "silero_vad.onnx").path
        guard let model = tinyasr_load_file(file, vad, &error, error.count) else {
            throw EngineError.cannotLoad(Self.message(error))
        }
        guard tinyasr_set_para_file(model, models.appending(path: "tinypar.tpar").path, &error, error.count) == 1 else {
            tinyasr_free(model)
            throw EngineError.cannotLoad(Self.message(error))
        }
        tinyasr_set_threads(model, 4)
        if code == "ar" { handles.arabic = model } else { handles.english = model }
        return model
    }

    private func detector() throws -> OpaquePointer {
        if let detector = handles.detector { return detector }
        let model = try Data(contentsOf: models.appending(path: "tinylid.bin"))
        let vad = try Data(contentsOf: models.appending(path: "silero_vad.onnx"))
        guard let loaded = model.withUnsafeBytes({ tinylid_load($0.bindMemory(to: UInt8.self).baseAddress, $0.count) }) else {
            throw EngineError.cannotLoad("tinylid.bin")
        }
        let accepted = vad.withUnsafeBytes { tinylid_set_vad(loaded, $0.bindMemory(to: UInt8.self).baseAddress, $0.count) }
        guard accepted == 0 else {
            tinylid_free(loaded)
            throw EngineError.cannotLoad("silero_vad.onnx")
        }
        handles.detector = loaded
        return loaded
    }

    private static func message(_ buffer: [CChar]) -> String {
        String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}
