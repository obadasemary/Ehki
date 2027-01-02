import EhkiCore
import Foundation
import Observation

@MainActor
@Observable
final class WordStore {
    private let file: URL
    private(set) var saveFailed = false
    private(set) var wasDamaged = false
    private var needsCopy = false

    @ObservationIgnored var onChange: (([Word], [Word]) -> Void)?
    @ObservationIgnored private var isTaking = false

    var words: [Word] {
        didSet {
            if !isTaking { onChange?(oldValue, words) }
            save()
        }
    }

    init(file: URL) {
        self.file = file
        do {
            words = try Word.decode(Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            words = []
        } catch {
            words = []
            wasDamaged = true
            needsCopy = true
            try? keepCopy()
        }
    }

    func take(_ shared: [Word]) {
        guard shared != words else { return }
        isTaking = true
        words = shared
        isTaking = false
    }

    private func keepCopy() throws {
        let files = FileManager.default
        var copy = file.appendingPathExtension("damaged")
        var number = 1
        while files.fileExists(atPath: copy.path), !files.contentsEqual(atPath: file.path, andPath: copy.path) {
            number += 1
            copy = file.appendingPathExtension("damaged-\(number)")
        }
        if !files.fileExists(atPath: copy.path) { try files.copyItem(at: file, to: copy) }
        needsCopy = false
    }

    private func save() {
        do {
            if needsCopy { try keepCopy() }
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Word.encode(words).write(to: file, options: .atomic)
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }
}
