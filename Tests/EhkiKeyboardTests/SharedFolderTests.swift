import CryptoKit
import EhkiCore
@testable import EhkiKeyboard
import Foundation
import Testing

final class SharedFolderTests {
    private let root = URL.temporaryDirectory.appending(path: "ehki-shared-\(UUID().uuidString)", directoryHint: .isDirectory)
    private let shared: SharedFolder
    private let key = SymmetricKey(size: .bits256)

    init() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        shared = SharedFolder(root)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    private func said(_ text: String, at time: Double = 0) -> SaidInKeyboard {
        SaidInKeyboard(date: Date(timeIntervalSince1970: time), text: text, heard: text, speakingTime: 2, waitingTime: 0.5)
    }

    @Test func theKeyboardReadsWhatTheAppWrote() {
        var copy = KeyboardCopy()
        copy.words = [Word(written: "staging", heard: ["ستيجنج"])]
        copy.theme = "sand"
        copy.keepsHistory = true
        #expect(shared.write(copy))
        #expect(shared.read() == copy)
        #expect(shared.read().cleanup.clean("بص على الستيجنج") == "بص على الـ staging")
    }

    @Test func withoutFullAccessItStillWorks() {
        let none = SharedFolder(nil)
        #expect(none.read() == KeyboardCopy())
        #expect(!none.write(KeyboardCopy()))
        #expect(none.read().cleanup.clean("صباح الخير") == "صباح الخير")
        none.noteKeyboardOpened()
        #expect(none.keyboardOpened == nil)
        let outbox = Outbox(none, key: key)
        #expect(!outbox.put(said("a")) && outbox.waiting().isEmpty && outbox.offer == nil)
    }

    @Test func aDamagedCopyIsIgnored() throws {
        try Data("{".utf8).write(to: root.appending(path: "keyboard.json"))
        #expect(shared.read() == KeyboardCopy())
    }

    @Test func packsAreUsedOnlyWhenAskedFor() {
        var copy = KeyboardCopy()
        #expect(copy.cleanup.clean("اعمل ميرج").contains("merge"))
        copy.writesEnglish = false
        #expect(!copy.cleanup.clean("اعمل ميرج").contains("merge"))
    }

    @Test func whatIsSaidWaitsSealedForTheApp() throws {
        let outbox = Outbox(shared, key: key)
        let (second, first) = (said("تاني كلام", at: 2), said("أول كلام", at: 1))
        #expect(outbox.put(second) && outbox.put(first) && outbox.put(first))
        #expect(outbox.waiting() == [first, second])
        let files = try FileManager.default.contentsOfDirectory(at: root.appending(path: "Said"), includingPropertiesForKeys: nil)
        for file in files { #expect(try Data(contentsOf: file).range(of: Data("كلام".utf8)) == nil) }
        #expect(Outbox(shared, key: SymmetricKey(size: .bits256)).waiting().isEmpty)
        outbox.remove([first.id])
        #expect(outbox.waiting() == [second])
    }

    @Test func theOfferIsNotHistory() {
        let outbox = Outbox(shared, key: key)
        let text = said("استنى")
        #expect(outbox.setOffer(text) && outbox.offer == text && outbox.waiting().isEmpty)
        outbox.setOffer(nil)
        #expect(outbox.offer == nil)
        outbox.put(text)
        outbox.setOffer(text)
        outbox.removeAll()
        #expect(outbox.waiting().isEmpty && outbox.offer == nil)
    }

    @Test func theAppKnowsTheKeyboardWasOpened() {
        #expect(shared.keyboardOpened == nil)
        shared.noteKeyboardOpened(at: Date(timeIntervalSince1970: 1_000))
        #expect(shared.keyboardOpened == Date(timeIntervalSince1970: 1_000))
    }
}

@MainActor
final class HandoverTests {
    private let root = URL.temporaryDirectory.appending(path: "ehki-shared-\(UUID().uuidString)", directoryHint: .isDirectory)
    private let shared: SharedFolder
    private let key = SymmetricKey(size: .bits256)

    init() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        shared = SharedFolder(root)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    private func said(_ text: String, at time: Double = 0) -> SaidInKeyboard {
        SaidInKeyboard(date: Date(timeIntervalSince1970: time), text: text, heard: text, speakingTime: 2, waitingTime: 0.5)
    }

    private func handOver(_ outbox: Outbox, keepsHistory: Bool = true, known: Set<UUID> = [], areSaved: Bool = true) async -> [String] {
        var added: [String] = []
        await outbox.handOver(keepsHistory: keepsHistory, known: { known }, add: { added.append($0.text) }, areSaved: { areSaved })
        return added
    }

    @Test func theAppTakesWhatWasSaidOnce() async {
        let outbox = Outbox(shared, key: key)
        outbox.put(said("second", at: 2))
        outbox.put(said("first", at: 1))
        #expect(await handOver(outbox) == ["first", "second"])
        #expect(outbox.waiting().isEmpty)
        #expect(await handOver(outbox).isEmpty)
    }

    @Test func whatCouldNotBeSavedWaitsAndIsNotAddedTwice() async {
        let outbox = Outbox(shared, key: key)
        let item = said("one")
        outbox.put(item)
        #expect(await handOver(outbox, areSaved: false) == ["one"])
        #expect(outbox.waiting() == [item])
        #expect(await handOver(outbox, known: [item.id]).isEmpty)
        #expect(outbox.waiting().isEmpty)
    }

    @Test func withHistoryOffNothingIsKept() async {
        let outbox = Outbox(shared, key: key)
        outbox.put(said("one"))
        #expect(await handOver(outbox, keepsHistory: false).isEmpty)
        #expect(outbox.waiting().isEmpty)
    }
}
