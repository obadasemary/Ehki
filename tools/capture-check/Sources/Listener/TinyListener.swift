import CaptureKit
import CListener
import Foundation

public enum ListenerError: Error {
    case cannotLoad(String)
}

public actor TinyListener: Listening {
    private struct Piece: Decodable {
        let text: String
        let join: Bool?
    }

    private final class Model: @unchecked Sendable {
        let pointer: OpaquePointer
        init(_ pointer: OpaquePointer) { self.pointer = pointer }
        deinit { tinyasr_free(pointer) }
    }

    private let model: Model

    public init(folder: URL) throws {
        var error = [CChar](repeating: 0, count: 1_024)
        guard let pointer = tinyasr_load_file(
            folder.appending(path: "ar.tzf").path, folder.appending(path: "silero_vad.onnx").path, &error, error.count)
        else { throw ListenerError.cannotLoad(Self.text(error)) }
        tinyasr_set_threads(pointer, 4)
        model = Model(pointer)
    }

    public func hear(_ samples: [Float]) throws -> String {
        guard !samples.isEmpty else { return "" }
        var error = [CChar](repeating: 0, count: 1_024)
        guard let file = tinyasr_file_new(model.pointer, "ar", 4, &error, error.count) else {
            throw ListenerError.cannotLoad(Self.text(error))
        }
        defer { tinyasr_file_free(file) }
        var text = ""
        func drain() throws {
            while let json = tinyasr_file_next(file) {
                for piece in try JSONDecoder().decode([Piece].self, from: Data(String(cString: json).utf8)) {
                    text += (piece.join == true ? "" : " ") + piece.text
                }
            }
        }
        samples.withUnsafeBufferPointer { tinyasr_file_push(file, $0.baseAddress, $0.count) }
        tinyasr_file_finish(file)
        try drain()
        return text
    }

    private static func text(_ buffer: [CChar]) -> String {
        String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}
