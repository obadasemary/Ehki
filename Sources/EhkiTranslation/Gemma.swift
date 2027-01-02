#if os(macOS)
import EhkiCore
import EhkiEngines
import Foundation

public struct Gemma: DownloadedTranslationService, AnsweringService {
    private struct Answer: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable {
                let content: String?
                let reasoning_content: String?
            }
            let message: Message
            let finish_reason: String?
        }
        let choices: [Choice]
    }

    private struct Question: Encodable {
        struct Message: Encodable {
            let role: String
            let content: String
        }
        struct Template: Encodable { let enable_thinking = false }

        let messages: [Message]
        let temperature = 0
        let max_tokens: Int
        let chat_template_kwargs = Template()
    }

    public static let fullName = "Gemma 4 12B"
    private static let web: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [:]
        configuration.timeoutIntervalForRequest = 300
        return URLSession(configuration: configuration)
    }()

    public let server: LlamaServer
    private let store: ModelStore
    private let package: ModelPackage

    public init(store: ModelStore, executable: URL, package: ModelPackage = .gemma, idleLimit: Duration = .seconds(15 * 60)) {
        self.store = store
        self.package = package
        server = LlamaServer(
            executable: executable,
            arguments: [
                "-m", store.location(of: package.files[0], in: package).path, "-ngl", "99", "-c", "8192", "--parallel", "1", "--cache-ram", "0", "--jinja",
            ],
            idleLimit: idleLimit
        )
    }

    public var spaceNeeded: Int64 { package.bytes }

    public func extraTime(for text: String) -> Duration { .seconds(10) + .milliseconds(25 * text.count) }

    public func downloadedPart() -> Double { store.downloadedPart(of: package) }

    public func install(progress: @escaping @Sendable (Double) -> Void) async throws -> String {
        try await store.install(package, progress: progress)
        return Self.fullName
    }

    public func updatePart() -> Double? { store.updatePart(of: package) }

    public func update(progress: @escaping @Sendable (Double) -> Void) async throws {
        try await store.install(package, progress: progress)
        await server.modelChanged()
    }

    public func account() async -> String? {
        await store.settle(package)
        return store.isInstalled(package) ? Self.fullName : nil
    }

    public func disconnect() async throws -> Bool {
        await server.stop()
        try await store.remove(package)
        return true
    }

    public func stop() async { await server.stop() }

    public func models() -> [TranslationModel] { [TranslationModel(id: package.folder, name: Self.fullName)] }

    public func prepare() async {
        guard store.isInstalled(package) else { return }
        try? await server.use { _ = try await ask($0, AIQuestion(instructions: TranslationRequest.instructions, text: TranslationRequest.wrapped(""), longestAnswer: 1)) }
    }

    public func translate(_ text: String, with _: TranslationModel) async throws -> String {
        let english = try await answer(to: text)
        guard TranslationText.keepsNumbers(of: text, in: english) else { throw TranslationProblem.missingNumber }
        return english
    }

    public var longestQuestion: Int { 6000 }

    public func answer(_ question: AIQuestion, with _: TranslationModel) async throws -> String {
        try await answer(question)
    }

    func answer(to text: String) async throws -> String {
        try await answer(AIQuestion(instructions: TranslationRequest.instructions, text: TranslationRequest.wrapped(text), longestAnswer: 200 + text.count))
    }

    private func answer(_ question: AIQuestion) async throws -> String {
        guard store.isInstalled(package) else { throw TranslationProblem.signedOut }
        do {
            let choice = try await server.use { try await ask($0, question) }
            guard choice.finish_reason == "stop", choice.message.reasoning_content?.isEmpty ?? true, let content = choice.message.content else {
                throw TranslationProblem.failed
            }
            return TranslationRequest.unwrapped(content)
        } catch let problem as TranslationProblem {
            throw problem
        } catch {
            try Task.checkCancellation()
            throw TranslationProblem.failed
        }
    }

    private func ask(_ connection: LlamaServer.Connection, _ question: AIQuestion) async throws -> Answer.Choice {
        var request = URLRequest(url: connection.url.appending(path: "v1/chat/completions"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(connection.key)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(Question(
            messages: [
                .init(role: "system", content: question.instructions), .init(role: "user", content: question.text),
            ],
            max_tokens: question.longestAnswer
        ))
        let (data, response) = try await Self.web.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, let choice = try JSONDecoder().decode(Answer.self, from: data).choices.first else {
            throw TranslationProblem.failed
        }
        return choice
    }
}
#endif
