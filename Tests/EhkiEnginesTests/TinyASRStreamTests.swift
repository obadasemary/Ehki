import EhkiCore
import EhkiEngines
import Foundation
import Testing

@Suite(.serialized)
struct TinyASRStreamTests {
    private static func speech(_ text: String, voice: String) throws -> [Float] {
        let file = URL.temporaryDirectory.appending(path: "ehki-said-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: file) }
        let say = Process()
        say.executableURL = URL(filePath: "/usr/bin/say")
        say.arguments = ["-v", voice, "-o", file.path, "--file-format=WAVE", "--data-format=LEI16@16000", text]
        try say.run()
        say.waitUntilExit()
        let data = try Data(contentsOf: file)
        let start = try #require(data.range(of: Data("data".utf8))).upperBound + 4
        return data[start...].withUnsafeBytes { bytes in
            (0..<bytes.count / 2).map { Float(Int16(littleEndian: bytes.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self))) / 32768 }
        }
    }

    private func push(_ samples: [Float], to stream: TinyASRStream) {
        for start in stride(from: 0, to: samples.count, by: 800) { stream.push(Array(samples[start..<min(start + 800, samples.count)])) }
    }

    @Test func itHearsBothLanguagesOneAfterTheOther() async throws {
        let stream = TinyASRStream(models: Fixtures.tinyASRModels)
        try await stream.begin(.arabic)
        try push(Self.speech("صباح الخير، أنا رايح السوق بكرة.", voice: "Majed"), to: stream)
        #expect(try await stream.finish().contains("صباح الخير"))
        try await stream.begin(.english)
        try push(Self.speech("Please move the meeting to tomorrow.", voice: "Samantha"), to: stream)
        #expect(try await stream.finish().lowercased().contains("meeting"))
    }

    @Test func cancelledSpeechIsNotInTheNextText() async throws {
        let stream = TinyASRStream(models: Fixtures.tinyASRModels)
        try await stream.begin(.arabic)
        try push(Self.speech("صباح الخير، أنا رايح السوق بكرة.", voice: "Majed"), to: stream)
        await stream.drop()
        #expect(try await stream.finish().isEmpty)
        try await stream.begin(.arabic)
        push([Float](repeating: 0, count: Audio.sampleRate), to: stream)
        #expect(try await stream.finish().isEmpty)
    }

    @Test func missingModelsAreAnErrorNotACrash() async {
        let stream = TinyASRStream(models: URL.temporaryDirectory.appending(path: "nothing-here"))
        await #expect(throws: (any Error).self) { try await stream.begin(.arabic) }
    }
}
