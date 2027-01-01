import EhkiCore
import Foundation
import Observation

@MainActor
@Observable
final class WordStore {
    private let file: URL
    private(set) var saveFailed = false
    private(set) var wasDamaged = false

    var words: [Word] { didSet { save() } }

    init(file: URL) {
        self.file = file
        guard let data = try? Data(contentsOf: file) else {
            words = []
            return
        }
        if let saved = try? Word.decode(data) {
            words = saved
        } else {
            words = []
            wasDamaged = true
            try? FileManager.default.copyItem(at: file, to: file.appendingPathExtension("damaged"))
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Word.encode(words).write(to: file, options: .atomic)
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }
}
