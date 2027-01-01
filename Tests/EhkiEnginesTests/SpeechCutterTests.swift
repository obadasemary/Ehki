import EhkiCore
import EhkiEngines
import Testing

struct SpeechCutterTests {
    private static let perSecond = Double(Audio.sampleRate) / Double(SpeechCutter.frame)
    private let cutter = SpeechCutter()

    private func probabilities(_ parts: [(seconds: Double, level: Float)]) -> [Float] {
        parts.flatMap { [Float](repeating: $0.level, count: Int(($0.seconds * Self.perSecond).rounded())) }
    }

    private func pieces(_ parts: [(seconds: Double, level: Float)]) -> [ClosedRange<Double>] {
        let found = probabilities(parts)
        return cutter.pieces(from: found, sampleCount: found.count * SpeechCutter.frame).map {
            Double($0.lowerBound) / 16000...Double($0.upperBound) / 16000
        }
    }

    @Test func quietHasNoPieces() {
        #expect(pieces([(60, 0.02)]).isEmpty)
        #expect(cutter.pieces(from: [], sampleCount: 0).isEmpty)
    }

    @Test(arguments: [Float(0.6), 0.9]) func doubtfulSoundAloneIsLeftOut(level: Float) {
        #expect(pieces([(5, 0.02), (0.8, level), (5, 0.02)]).isEmpty)
    }

    @Test func aVeryShortClearAnswerIsKept() throws {
        let piece = try #require(pieces([(5, 0.02), (0.16, 0.99), (5, 0.02)]).first)
        #expect(abs(piece.lowerBound - 4.8) < 0.05)
        #expect(abs(piece.upperBound - 5.36) < 0.05)
    }

    @Test func aClickIsLeftOut() {
        #expect(pieces([(5, 0.02), (0.064, 0.99), (5, 0.02)]).isEmpty)
    }

    @Test func unclearSpeechBesideClearSpeechIsKept() throws {
        let found = pieces([(5, 0.02), (4, 0.99), (1, 0.02), (1, 0.7), (5, 0.02)])
        #expect(found.count == 1)
        #expect(try #require(found.first).upperBound > 11)
    }

    @Test func aShortAnswerJoinsTheSpeechNearIt() {
        #expect(pieces([(1, 0.02), (1, 0.99), (4, 0.02), (6, 0.99), (1, 0.02)]).count == 1)
        #expect(pieces([(1, 0.02), (6, 0.99), (4, 0.02), (6, 0.99), (1, 0.02)]).count == 2)
        #expect(pieces([(1, 0.02), (1, 0.99), (6, 0.02), (6, 0.99), (1, 0.02)]).count == 2)
    }

    @Test func longSpeechIsCutAtItsQuietestPlace() {
        let found = pieces([(1, 0.02), (20, 0.99), (0.2, 0.4), (20, 0.99), (1, 0.02)])
        #expect(found.count == 2)
        #expect(abs(found[0].upperBound - 21.1) < 0.2)
        #expect(found[1].lowerBound == found[0].upperBound)
    }

    @Test func piecesAreInOrderAndNeverTooLong() {
        var parts: [(seconds: Double, level: Float)] = []
        for index in 0..<400 {
            parts.append((Double((index * 7919) % 90) / 10 + 0.1, 0.99))
            parts.append((Double((index * 104_729) % 40) / 10 + 0.1, index % 5 == 0 ? 0.45 : 0.01))
        }
        let found = probabilities(parts)
        let count = found.count * SpeechCutter.frame - 100
        let ranges = cutter.pieces(from: found, sampleCount: count)
        #expect(ranges.count > 50)
        #expect(ranges.allSatisfy { $0.count <= Audio.sampleRate * 30 && $0.upperBound <= count && $0.lowerBound >= 0 })
        #expect(zip(ranges, ranges.dropFirst()).allSatisfy { $0.upperBound <= $1.lowerBound })
    }
}
