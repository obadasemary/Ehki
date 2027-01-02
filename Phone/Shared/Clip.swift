#if targetEnvironment(simulator)
import EhkiCore
import Foundation

final class Clip {
    private let samples: [Float]
    private var place = 0

    init() {
        let data = Bundle.main.url(forResource: "clip", withExtension: "wav").flatMap { try? Data(contentsOf: $0) } ?? Data()
        let start = data.range(of: Data("data".utf8)).map { $0.upperBound + 4 } ?? data.endIndex
        samples = Data(data[min(start, data.endIndex)...]).withUnsafeBytes { raw in
            raw.bindMemory(to: Int16.self).map { Float($0) / 32_768 }
        }
    }

    func read(_ count: Int) -> [Float] {
        let part = Array(samples[min(place, samples.count)..<min(place + count, samples.count)])
        place += count
        return part + [Float](repeating: 0, count: count - part.count)
    }
}
#endif
