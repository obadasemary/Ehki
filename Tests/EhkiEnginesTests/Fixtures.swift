import Foundation

enum Fixtures {
    static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let tinyASRModels = root.appending(path: "Vendor/tinyasr/models")
    static let hasRecordings = FileManager.default.fileExists(atPath: recording("01").path)

    static func recording(_ name: String) -> URL {
        root.appending(path: "recordings/\(name).wav")
    }

    static func samples(_ name: String) throws -> [Float] {
        let data = try Data(contentsOf: recording(name))
        guard let marker = data.range(of: Data("data".utf8)) else { return [] }
        return data[(marker.upperBound + 4)...].withUnsafeBytes { bytes in
            (0..<bytes.count / 2).map { Float(Int16(littleEndian: bytes.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self))) / 32768 }
        }
    }
}
