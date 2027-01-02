import EhkiCore

enum SpeechPieces {
    private static let longestPiece = Audio.sampleRate * 30

    static func of(_ samples: [Float]) -> [ArraySlice<Float>] {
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
}
