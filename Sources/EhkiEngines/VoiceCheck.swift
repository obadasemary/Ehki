#if os(macOS)
import EhkiCore

public struct VoiceCheck: Sendable {
    private static let chunk = Audio.sampleRate * 30
    private let helper: ListenerHelper
    private let cutter: SpeechCutter

    public init(helper: ListenerHelper, cutter: SpeechCutter = SpeechCutter()) {
        self.helper = helper
        self.cutter = cutter
    }

    public func pieces(of source: some AudioSource) async throws -> [Range<Int>] {
        try await cutter.pieces(from: probabilities(of: source), sampleCount: source.sampleCount)
    }

    public func probabilities(of source: some AudioSource) async throws -> [Float] {
        do {
            return try await read(source)
        } catch EngineError.serverStopped {
            return try await read(source)
        }
    }

    private func read(_ source: some AudioSource) async throws -> [Float] {
        let count = try source.sampleCount
        guard count > 0 else { return [] }
        var found: [Float] = []
        do {
            for start in stride(from: 0, to: count, by: Self.chunk) {
                let samples = try source.samples(in: start..<min(count, start + Self.chunk))
                if !samples.isEmpty { found += try await helper.voice(in: samples) }
            }
            return try await found + helper.voice(in: [])
        } catch {
            await helper.stop()
            throw error
        }
    }
}
#endif
