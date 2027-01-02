import CryptoKit
import EhkiCore
import EhkiTranslation
import Foundation
import Testing

final class GemmaTests {
    private let folder = URL.temporaryDirectory.appending(path: "ehki-gemma-\(UUID().uuidString)")
    private let model = TranslationModel(id: "Gemma", name: "Gemma")
    private let content = Data("a model".utf8)

    deinit { try? FileManager.default.removeItem(at: folder) }

    private var asked: URL { folder.appending(path: "asked") }

    private func package(url: URL = URL(string: "http://127.0.0.1:1/model.gguf")!) -> ModelPackage {
        let sha = SHA256.hash(data: content).map { String(format: "%02x", $0) }.joined()
        return ModelPackage(folder: "Gemma", files: [ModelFile(name: "model.gguf", url: url, bytes: Int64(content.count), sha256: sha)])
    }

    private func gemma(answering answer: String = "", isInstalled: Bool = true, delay: Int = 0, script: String? = nil) throws -> Gemma {
        let store = ModelStore(folder: folder)
        let file = store.location(of: package().files[0], in: package())
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if isInstalled { try content.write(to: file) }
        try Data(answer.utf8).write(to: folder.appending(path: "answer"))
        let program = folder.appending(path: "server")
        try Data("#!/bin/sh\n\(script ?? Self.server(delay: delay))\n".utf8).write(to: program)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
        return Gemma(store: store, executable: program, package: package())
    }

    private static func server(delay: Int) -> String {
        #"""
        here=$(dirname "$0")
        echo "$@" > "$here/arguments"
        while [ "$1" != "--port" ]; do shift; done
        exec /usr/bin/perl -MIO::Socket::INET -e '
          my ($port, $here, $delay) = @ARGV;
          my $s = IO::Socket::INET->new(LocalAddr => "127.0.0.1", LocalPort => $port, Listen => 5, ReuseAddr => 1) or die;
          $SIG{PIPE} = "IGNORE";
          while (my $c = $s->accept) {
            my ($first, $length, $key) = (scalar <$c>, 0, "");
            while (<$c>) { last if /^\r\n$/; $length = $1 if /^Content-Length: (\d+)/i; $key = $1 if /^Authorization: (.*)\r\n/i }
            my $body = "ok";
            if ($first =~ /^POST/) {
              read($c, my $question, $length);
              open(my $out, ">>", "$here/asked"); print $out "$question\n"; close $out;
              my $isWarmUp = $question =~ /<dictation><\\?\/dictation>/;
              sleep $delay unless $isWarmUp;
              open(my $in, "<", "$here/answer"); local $/; $body = <$in>;
              $body = "{}" if $key ne "Bearer $ENV{LLAMA_API_KEY}";
            }
            print $c "HTTP/1.1 200 OK\r\nContent-Length: " . length($body) . "\r\nConnection: close\r\n\r\n$body"; close $c
          }
        ' "$2" "$here"
        """# + " \(delay)"
    }

    private static func says(_ text: String, _ finish: String = "stop", thinking: String = "") -> String {
        let answer: [String: Any] = ["choices": [["finish_reason": finish, "message": ["content": text, "reasoning_content": thinking]]]]
        return String(decoding: try! JSONSerialization.data(withJSONObject: answer), as: UTF8.self)
    }

    private func questions() throws -> [[String: Any]] {
        try String(contentsOf: asked, encoding: .utf8).split(separator: "\n").compactMap {
            try JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any]
        }
    }

    @Test func itAsksWithTheSameInstructionsAndNoThinking() async throws {
        let gemma = try gemma(answering: Self.says("<dictation>Send 3 files.</dictation>"))
        await gemma.prepare()
        #expect(try await gemma.translate("ابعت 3 ملفات", with: model) == "Send 3 files.")
        await gemma.stop()
        let asked = try questions()
        #expect(asked.count == 2)
        #expect(asked[0]["max_tokens"] as? Int == 1)
        let last = try #require(asked.last)
        #expect(last["temperature"] as? Int == 0)
        #expect((last["chat_template_kwargs"] as? [String: Bool]) == ["enable_thinking": false])
        let messages = try #require(last["messages"] as? [[String: String]])
        #expect(messages.map { $0["role"] } == ["system", "user"])
        #expect(messages[0]["content"]?.hasPrefix("You are a translator inside a dictation app.") == true)
        #expect(messages[1]["content"] == "<dictation>ابعت 3 ملفات</dictation>")
        let arguments = try String(contentsOf: folder.appending(path: "arguments"), encoding: .utf8)
        #expect(arguments.contains("--host 127.0.0.1") && arguments.contains("--offline") && arguments.contains("--jinja"))
    }

    @Test(arguments: [
        (says("The bill is 328."), TranslationProblem.missingNumber), (says("The bill is 382", "length"), .failed),
        (says("The bill is 382", thinking: "Hmm"), .failed), ("{}", .failed), ("not json", .failed),
    ])
    func aBadAnswerIsAProblem(answer: String, problem: TranslationProblem) async throws {
        let gemma = try gemma(answering: answer)
        await #expect(throws: problem) { try await gemma.translate("الفاتورة 382", with: model) }
        await gemma.stop()
    }

    @Test func aServerThatCannotStartIsAProblem() async throws {
        let gemma = try gemma(script: "exit 1")
        await #expect(throws: TranslationProblem.failed) { try await gemma.translate("نص", with: model) }
    }

    @Test func aMissingModelStartsNothing() async throws {
        let gemma = try gemma(isInstalled: false)
        #expect(await gemma.account() == nil)
        await gemma.prepare()
        await #expect(throws: TranslationProblem.signedOut) { try await gemma.translate("نص", with: model) }
        #expect(await !gemma.server.isRunning)
    }

    @Test func cancellingEndsTheWait() async throws {
        let gemma = try gemma(answering: Self.says("Text"), delay: 20)
        let start = ContinuousClock.now
        let asking = Task { [gemma, model] in try await gemma.translate("نص", with: model) }
        while !FileManager.default.fileExists(atPath: asked.path), ContinuousClock.now - start < .seconds(10) { try await Task.sleep(for: .milliseconds(10)) }
        asking.cancel()
        await #expect(throws: CancellationError.self) { try await asking.value }
        #expect(ContinuousClock.now - start < .seconds(12))
        await gemma.stop()
    }

    @Test func removingStopsTheServerAndFreesTheSpace() async throws {
        let gemma = try gemma(answering: Self.says("Text"))
        await gemma.prepare()
        #expect(await gemma.server.isRunning)
        #expect(try await gemma.disconnect())
        #expect(await !gemma.server.isRunning)
        #expect(await gemma.account() == nil && gemma.downloadedPart() == 0)
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "Gemma").path))
    }

    @Test func longerTextGetsMoreTime() throws {
        let gemma = try gemma()
        #expect(gemma.extraTime(for: "") == .seconds(10))
        #expect(gemma.extraTime(for: String(repeating: "ا", count: 400)) == .seconds(20))
    }
}
