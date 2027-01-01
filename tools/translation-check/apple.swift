import Foundation
import Translation

struct Line: Decodable { let id: String; let text: String }
struct Out: Encodable { let out: String; let last: Double }
struct Result: Encodable { let name: String; let lines: [String: Out] }

@main struct Check {
    static func main() async throws {
        let lines = try JSONDecoder().decode([Line].self, from: Data(contentsOf: URL(filePath: CommandLine.arguments[1])))
        let arabic = Locale.Language(identifier: "ar-AE"), english = Locale.Language(identifier: "en-US")
        print("status", await LanguageAvailability().status(from: arabic, to: english))
        let session = TranslationSession(installedSource: arabic, target: english)
        var done: [String: Out] = [:]
        let clock = ContinuousClock()
        for line in lines {
            var text = ""
            let spent = try await clock.measure { text = try await session.translate(line.text).targetText }
            done[line.id] = Out(out: text, last: spent / .seconds(1))
        }
        let times = lines.dropFirst().map { done[$0.id]!.last }.sorted()
        print("first line", done[lines[0].id]!.last, "median", times[times.count / 2], "slowest", times.last!)
        try JSONEncoder().encode(Result(name: "apple", lines: done)).write(to: URL(filePath: CommandLine.arguments[2]))
    }
}
