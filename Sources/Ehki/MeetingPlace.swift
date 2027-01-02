import CryptoKit
import EhkiLibrary
import EhkiMeetings
import EhkiMeetingSound
import Foundation

struct NoMeetingSound: CaptureSource {
    private struct Nothing: Capturing {
        func opening() -> Opening { .waiting }
        func stop() async {}
    }

    func now() -> Double { ProcessInfo.processInfo.systemUptime }
    func open(microphone _: String?, _: Sink) -> any Capturing { Nothing() }
    func usesHeadphones() -> Bool? { nil }
    func playTestSound() async {}
}

extension Place {
    var meetingsFolder: URL { folder.appending(path: "Meetings", directoryHint: .isDirectory) }

    var makeMeetingStore: @Sendable () throws -> MeetingStore {
        if let openMeetings { return openMeetings }
        let folder = meetingsFolder
        guard listensToKeys else { return { try MeetingStore(folder: folder, key: SymmetricKey(size: .bits256)) } }
        return { try MeetingStore(folder: folder, key: LibraryKey.load()) }
    }

    var callSound: any CaptureSource { meetingSound ?? (listensToKeys ? MacMeetingSound() : NoMeetingSound()) }
}
