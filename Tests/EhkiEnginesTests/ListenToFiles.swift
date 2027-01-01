import EhkiCore
import EhkiEngines
import Foundation
import Testing

private let settings = ProcessInfo.processInfo.environment

@Suite(.serialized, .enabled(if: settings["EHKI_LISTEN_TO"] != nil))
struct ListenToFiles {
    private struct Line: Encodable {
        let file: String
        let start: Double
        let end: Double
        let text: String?
        let isCertain: Bool?
        let isComplete: Bool?
    }

    @Test func writesWhatItHears() async throws {
        let list = try String(contentsOfFile: #require(settings["EHKI_LISTEN_TO"]), encoding: .utf8)
        let output = URL(filePath: try #require(settings["EHKI_WRITE_TO"]))
        let engine = CohereEngine(helper: Fixtures.listener(speechModel: URL(filePath: settings["EHKI_COHERE"] ?? "/")))
        FileManager.default.createFile(atPath: output.path, contents: nil)
        let file = try FileHandle(forWritingTo: output)
        func write(_ line: Line) throws {
            try file.write(contentsOf: JSONEncoder().encode(line) + Data("\n".utf8))
        }
        for path in list.split(separator: "\n").map(String.init) {
            let source = AudioFileSource(URL(filePath: path))
            if settings["EHKI_CUT_ONLY"] != nil {
                for piece in try await engine.voiceCheck.pieces(of: source) {
                    try write(Line(file: path, start: Double(piece.lowerBound) / 16000, end: Double(piece.upperBound) / 16000, text: nil, isCertain: nil, isComplete: nil))
                }
            } else {
                for try await piece in engine.pieces(of: source) {
                    try write(Line(file: path, start: piece.start, end: piece.end, text: piece.text, isCertain: piece.isCertain, isComplete: piece.isComplete))
                }
            }
        }
        await engine.helper.stop()
    }
}
