#if os(macOS)
import Foundation
import EhkiCore

public struct QwenCleoEngine: SpeechEngine {
    private struct Answer: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String }
            let message: Message
            let finish_reason: String?
        }
        let choices: [Choice]
    }

    private static let longestPiece = Audio.sampleRate * 30

    public let server: LlamaServer
    private let model: URL
    private let projector: URL

    public init(executable: URL, model: URL, projector: URL, idleLimit: Duration = .seconds(15 * 60)) {
        self.model = model
        self.projector = projector
        server = LlamaServer(
            executable: executable,
            arguments: ["-m", model.path, "--mmproj", projector.path, "-ngl", "99", "-c", "4096", "--parallel", "1", "--cache-ram", "0"],
            idleLimit: idleLimit
        )
    }

    public func prepare() async throws {
        try checkModel()
        try await server.use { _ in }
    }

    public func transcribe(_ samples: [Float], language _: SpokenLanguage) async throws -> String {
        try checkModel()
        return try await server.use { connection in
            var parts: [String] = []
            for piece in Self.pieces(of: samples) {
                try Task.checkCancellation()
                parts.append(try await ask(connection, about: piece))
            }
            return parts.filter { !$0.isEmpty }.joined(separator: " ")
        }
    }

    private func checkModel() throws {
        guard FileManager.default.fileExists(atPath: model.path), FileManager.default.fileExists(atPath: projector.path) else {
            throw EngineError.modelMissing
        }
    }

    private func ask(_ connection: LlamaServer.Connection, about samples: ArraySlice<Float>) async throws -> String {
        let limit = 64 + samples.count * 12 / Audio.sampleRate
        let body: [String: Any] = [
            "messages": [["role": "user", "content": [[
                "type": "input_audio",
                "input_audio": ["data": Self.wav(samples).base64EncodedString(), "format": "wav"],
            ]]]],
            "temperature": 0,
            "max_tokens": limit,
            "cache_prompt": false,
        ]
        var request = URLRequest(url: connection.url.appending(path: "v1/chat/completions"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(connection.key)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let choice = try JSONDecoder().decode(Answer.self, from: data).choices.first,
              choice.finish_reason != "length"
        else { throw EngineError.badAnswer }
        return Self.text(from: choice.message.content)
    }

    static func text(from answer: String) -> String {
        let text = answer.range(of: "<asr_text>").map { String(answer[$0.upperBound...]) } ?? answer
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func pieces(of samples: [Float]) -> [ArraySlice<Float>] {
        var pieces: [ArraySlice<Float>] = []
        var start = 0
        while samples.count - start > longestPiece {
            let cut = quietest(in: samples, from: start + longestPiece * 2 / 3, to: start + longestPiece)
            pieces.append(samples[start..<cut])
            start = cut
        }
        if start < samples.count { pieces.append(samples[start...]) }
        return pieces
    }

    private static func quietest(in samples: [Float], from: Int, to: Int) -> Int {
        let window = Audio.sampleRate / 5
        var best = (energy: Float.infinity, at: to)
        for start in stride(from: from, to: to - window, by: window / 2) {
            let energy = samples[start..<start + window].reduce(0) { $0 + $1 * $1 }
            if energy < best.energy { best = (energy, start + window / 2) }
        }
        return best.at
    }

    static func wav(_ samples: ArraySlice<Float>) -> Data {
        var data = Data(capacity: 44 + samples.count * 2)
        func add<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8)
        add(UInt32(36 + samples.count * 2))
        data.append(contentsOf: "WAVEfmt ".utf8)
        add(UInt32(16))
        add(UInt16(1))
        add(UInt16(1))
        add(UInt32(Audio.sampleRate))
        add(UInt32(Audio.sampleRate * 2))
        add(UInt16(2))
        add(UInt16(16))
        data.append(contentsOf: "data".utf8)
        add(UInt32(samples.count * 2))
        for sample in samples { add(Int16(max(-1, min(1, sample)) * 32767)) }
        return data
    }
}
#endif
