import Foundation
import Testing

struct LicenceTests {
    private static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func text(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appending(path: path), encoding: .utf8)
    }

    private func carried() throws -> [(name: String, source: String)] {
        try text("scripts/licenses.sh").split(separator: "\n").compactMap { line in
            let parts = line.replacing("LIST=\"", with: "").split(separator: "|")
            guard parts.count == 3, parts[0].hasSuffix(".txt") || parts[0].hasSuffix(".html") else { return nil }
            return (String(parts[0]), String(parts[1]))
        }
    }

    @Test func theDocumentNamesExactlyTheLicencesTheAppCarries() throws {
        let named = try text("THIRD-PARTY.md").matches(of: /`([^`\/]+\.(?:txt|html))`/).map { String($0.1) }
        #expect(try Set(named) == Set(carried().map(\.name)).subtracting(["Ehki.txt"]))
    }

    @Test func everyLicenceKeptInTheRepositoryIsThere() throws {
        let kept = try carried().map(\.source).filter { $0.hasPrefix("Licenses/") }
        let files = try FileManager.default.contentsOfDirectory(atPath: Self.root.appending(path: "Licenses").path).filter { $0.hasSuffix(".txt") }
        #expect(Set(kept) == Set(files.map { "Licenses/\($0)" }))
        for source in kept { #expect(try !text(source).isEmpty) }
    }

    @Test func theApacheLicenceSitsBesideTinyASRsHeaders() throws {
        #expect(try text("Sources/CTinyASR/LICENSE").contains("Apache License"))
    }
}
