#if os(macOS)
import EhkiCore
import Foundation

enum ProgramText {
    static let extraTime = Duration.seconds(10)
    private static let joiner = "\u{2060}"

    private static let busy = ["not your usage limit", "overloaded"]
    private static let signedOut = [
        "not logged in", "please run /login", "authentication required", "authentication_error", "invalid api key", "oauth token", "not signed in",
        "unauthenticated", "sign in to",
    ]
    private static let overLimit = ["hit your", "usage limit", "limit reached", "usage credits", "quota", "resource_exhausted", "credit balance"]
    private static let offline = ["unable to connect", "no internet", "can't reach", "network is unreachable", "no such host", "enotfound", "could not resolve host"]

    static func question(_ text: String) -> String {
        TranslationRequest.wrapped(safe(text))
    }

    static func safe(_ text: String) -> String { text.replacingOccurrences(of: "@", with: "@" + joiner) }

    static func answer(_ text: String) -> String {
        TranslationRequest.unwrapped(text.replacingOccurrences(of: joiner, with: ""))
    }

    static func problem(_ text: String) -> TranslationProblem {
        let text = text.lowercased().replacingOccurrences(of: "’", with: "'")
        func says(_ phrases: [String]) -> Bool { phrases.contains(where: text.contains) }
        if says(busy) { return .failed }
        if says(signedOut) { return .signedOut }
        if says(overLimit) { return .overLimit }
        return says(offline) ? .offline : .failed
    }

    static func problem(_ answer: ProgramAnswer) -> TranslationProblem {
        problem(String(decoding: answer.errors + answer.output, as: UTF8.self))
    }
}

struct ProgramFolder: Sendable {
    let root: URL

    func empty(_ name: String) throws -> URL {
        let folder = root.appending(path: name)
        let files = FileManager.default
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            for file in try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) { try files.removeItem(at: file) }
        } catch {
            throw TranslationProblem.failed
        }
        return folder
    }
}
#endif
