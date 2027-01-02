import Foundation

public struct AIQuestion: Equatable, Sendable {
    public let instructions: String
    public let text: String
    public let longestAnswer: Int

    public init(instructions: String, text: String, longestAnswer: Int) {
        self.instructions = instructions
        self.text = text
        self.longestAnswer = longestAnswer
    }
}

public protocol AnsweringService: Sendable {
    var longestQuestion: Int { get }
    func answer(_ question: AIQuestion, with model: TranslationModel) async throws -> String
}

extension AIQuestion {
    public static let longestOnline = 24_000
}
