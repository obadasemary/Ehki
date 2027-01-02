import EhkiCore

public struct SpeechCutter: Equatable, Sendable {
    public static let frame = 512

    public var speech: Float = 0.5
    public var silence: Float = 0.35
    public var certain: Float = 0.94
    public var certainFrames = 4
    public var shortestPause = 0.3
    public var shortestDoubtful = 0.25
    public var padding = 0.2
    public var longestStretch = 29.0
    public var longestPiece = 30.0
    public var joinedPause = 1.5
    public var shortPiece = 4.0
    public var joinedPauseNearShort = 5.0

    public init() {}

    public func pieces(from probabilities: [Float], sampleCount: Int) -> [Range<Int>] {
        allPieces(from: probabilities, sampleCount: sampleCount).filter { isClearSpeech(in: $0, probabilities) }
    }

    public func allPieces(from probabilities: [Float], sampleCount: Int) -> [Range<Int>] {
        let stretches = stretches(in: probabilities)
            .filter { Self.samples($0.count) > samples(shortestDoubtful) || isCertain(probabilities[$0]) }
            .flatMap { split($0, probabilities) }
            .map { Self.samples($0.lowerBound)..<min(sampleCount, Self.samples($0.upperBound)) }
            .filter { !$0.isEmpty }
        return joined(padded(stretches, sampleCount))
    }

    public func isClearSpeech(in piece: Range<Int>, _ probabilities: [Float]) -> Bool {
        isCertain(probabilities[(piece.lowerBound / Self.frame..<piece.upperBound / Self.frame + 1).clamped(to: probabilities.indices)])
    }

    private func stretches(in probabilities: [Float]) -> [Range<Int>] {
        let pause = samples(shortestPause) / Self.frame + 1
        var found: [Range<Int>] = []
        var start: Int?
        var quiet: Int?
        for (index, probability) in probabilities.enumerated() {
            if probability >= speech {
                start = start ?? index
                quiet = nil
            } else if let from = start, probability < silence {
                let since = quiet ?? index
                quiet = since
                guard index - since >= pause else { continue }
                found.append(from..<since)
                start = nil
                quiet = nil
            }
        }
        if let start { found.append(start..<probabilities.count) }
        return found
    }

    private func isCertain(_ probabilities: ArraySlice<Float>) -> Bool {
        (probabilities.max() ?? 0) >= certain && probabilities.count { $0 >= speech } >= certainFrames
    }

    private func split(_ stretch: Range<Int>, _ probabilities: [Float]) -> [Range<Int>] {
        let longest = samples(longestStretch) / Self.frame
        var parts: [Range<Int>] = []
        var start = stretch.lowerBound
        while stretch.upperBound - start > longest {
            let middle = start + longest / 2
            let cut = (middle..<start + longest).min { level(around: $0, probabilities) < level(around: $1, probabilities) } ?? start + longest
            parts.append(start..<cut)
            start = cut
        }
        return parts + [start..<stretch.upperBound]
    }

    private func level(around index: Int, _ probabilities: [Float]) -> Float {
        probabilities[max(0, index - 3)..<min(probabilities.count, index + 4)].reduce(0, +)
    }

    private func padded(_ stretches: [Range<Int>], _ sampleCount: Int) -> [Range<Int>] {
        stretches.indices.map { index in
            let before = index == 0 ? stretches[index].lowerBound : (stretches[index].lowerBound - stretches[index - 1].upperBound) / 2
            let after = index + 1 == stretches.count
                ? sampleCount - stretches[index].upperBound : (stretches[index + 1].lowerBound - stretches[index].upperBound) / 2
            return stretches[index].lowerBound - min(before, samples(padding))..<stretches[index].upperBound + min(after, samples(padding))
        }
    }

    private func joined(_ stretches: [Range<Int>]) -> [Range<Int>] {
        stretches.reduce(into: []) { pieces, stretch in
            guard let last = pieces.last, stretch.upperBound - last.lowerBound <= samples(longestPiece) else { return pieces.append(stretch) }
            let gap = stretch.lowerBound - last.upperBound
            let allowed = last.count < samples(shortPiece) ? joinedPauseNearShort : joinedPause
            if gap < samples(allowed) { pieces[pieces.count - 1] = last.lowerBound..<stretch.upperBound } else { pieces.append(stretch) }
        }
    }

    private func samples(_ seconds: Double) -> Int { Int(seconds * Double(Audio.sampleRate)) }
    private static func samples(_ frames: Int) -> Int { frames * frame }
}
