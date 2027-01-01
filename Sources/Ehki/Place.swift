import AppKit
import AVFoundation
import EhkiCore
import EhkiLibrary

struct Microphone: Identifiable, Equatable {
    let id: String
    let name: String
}

@MainActor
struct Place {
    typealias MakeRecorder = (_ device: @escaping @Sendable () async -> String?, _ level: @escaping @Sendable (Float) -> Void) -> any Recording

    var folder = URL.applicationSupportDirectory.appending(path: "Ehki")
    var defaults = UserDefaults.standard
    var listensToKeys = true
    var showsEdgeMark = true
    var looksForUpdates: Bool { listensToKeys && Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil }
    var openLibrary: @Sendable () throws -> any DictationLibrary = {
        try EncryptedLibrary(folder: EncryptedLibrary.standardFolder, key: LibraryKey.load())
    }
    var setLibraryAside: @Sendable () throws -> Void = { try EncryptedLibrary.setAside() }
    var canListen = { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }
    var canType = { AXIsProcessTrusted() }
    var microphones = { MicrophoneRecorder.devices.map { Microphone(id: $0.uniqueID, name: $0.localizedName) } }
    var defaultMicrophone = { AVCaptureDevice.default(for: .audio).map { Microphone(id: $0.uniqueID, name: $0.localizedName) } }
    var makeRecorder: MakeRecorder = { MicrophoneRecorder(device: $0, level: $1) }
    var makeMeter: MakeRecorder = { MicrophoneRecorder(keepsSound: false, device: $0, level: $1) }
}
