import AppKit
import AVFoundation
import EhkiCore
import EhkiLibrary
import EhkiMeetings
import EhkiTranslation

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
    static var real: Place { Place(iCloud: ICloudParts.ofThisApp()) }
    var openLibrary: @Sendable () throws -> any DictationLibrary = {
        try EncryptedLibrary(folder: EncryptedLibrary.standardFolder, key: LibraryKey.load())
    }
    var setLibraryAside: @Sendable () throws -> Void = { try EncryptedLibrary.setAside() }
    var iCloud: ICloudParts?
    var openMeetings: (@Sendable () throws -> MeetingStore)?
    var meetingSound: (any CaptureSource)?
    var meetingListener: (any MeetingListener)?
    var memory = ProcessInfo.processInfo.physicalMemory
    var translationWays: [TranslatorID: TranslationWay]?
    var toolUpdaters: [TranslatorID: any ProgramUpdating]?
    var openPage: @Sendable (URL) async -> Void = { url in await MainActor.run { _ = NSWorkspace.shared.open(url) } }
    var canListen = { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }
    var canType = { AXIsProcessTrusted() }
    var microphones = { MicrophoneRecorder.devices.map { Microphone(id: $0.uniqueID, name: $0.localizedName) } }
    var defaultMicrophone = { AVCaptureDevice.default(for: .audio).map { Microphone(id: $0.uniqueID, name: $0.localizedName) } }
    var programUpdates: [TranslatorID: any ProgramUpdating] {
        toolUpdaters ?? (listensToKeys ? [.claudeCode: ProgramUpdater(.claudeCode), .antigravity: ProgramUpdater(.antigravity)] : [:])
    }
    var translators: [TranslatorID: TranslationWay] {
        if let translationWays { return translationWays }
        guard listensToKeys else {
            return [
                .chatGPT: .browser(ChatGPT(addresses: .nowhere, secret: MemorySecret())),
                .gemma: .download(Gemma(store: ModelStore(folder: URL(filePath: "/dev/null")), executable: URL(filePath: "/dev/null"))),
                .claudeCode: .program(ClaudeCode(runner: NoPrograms())),
                .claudeKey: .key(KeyAccount(.claude("https://nowhere.invalid"), secret: MemorySecret())),
                .antigravity: .program(Antigravity(runner: NoPrograms())),
                .geminiKey: .key(KeyAccount(.gemini("https://nowhere.invalid"), secret: MemorySecret())),
            ]
        }
        return [
            .chatGPT: .browser(ChatGPT()), .gemma: .download(Gemma(
                store: ModelStore(folder: folder.appending(path: "Models")), executable: Bundle.main.bundleURL.appending(path: "Contents/Helpers/llama-server")
            )),
            .claudeCode: .program(ClaudeCode()), .claudeKey: .key(KeyAccount(.claude())),
            .antigravity: .program(Antigravity()), .geminiKey: .key(KeyAccount(.gemini())),
        ]
    }
    var makeRecorder: MakeRecorder = { MicrophoneRecorder(device: $0, level: $1) }
    var makeMeter: MakeRecorder = { MicrophoneRecorder(keepsSound: false, device: $0, level: $1) }
    var areKeysRunning: (() -> Bool)?
    var canAskForMicrophone = { AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined }
    var askForMicrophone: () async -> Void = { _ = await AVCaptureDevice.requestAccess(for: .audio) }
    var askForAccessibility: () -> Void = { _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }
    var openPrivacy: (String) -> Void = { pane in
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
    var showInFinder: () -> Void = { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
    var reopen: () -> Void = { Reopening.start() }
    var present: (NSWindow, NSApplication.ActivationPolicy, _ overOthers: Bool) -> Void = { window, policy, overOthers in
        NSApp.setActivationPolicy(policy)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        if overOthers { window.orderFrontRegardless() }
    }
    var showTheme: (ThemeName) -> Void = { ThemeIcon.show($0) }
    var hide: (NSWindow) -> Void = { $0.orderOut(nil) }
    var float: (NSPanel) -> Void = { $0.orderFrontRegardless() }
}
