import Foundation
import Observation

public protocol Recording: Sendable {
    func start() async throws
    func stop() async -> [Float]
}

public enum InsertionResult: Equatable, Sendable {
    case inserted
    case pasted
    case refused
}

@MainActor
public protocol Inserting: AnyObject {
    func rememberTarget()
    func insert(_ text: String) async -> InsertionResult
}

public struct DictationOptions: Sendable {
    public var listener: Listener
    public var language: SpokenLanguage
    public var cleanup: Cleanup

    public init(listener: Listener, language: SpokenLanguage, cleanup: Cleanup) {
        self.listener = listener
        self.language = language
        self.cleanup = cleanup
    }
}

public struct WrittenDictation: Equatable, Sendable {
    public let text: String
    public let heard: String
    public let listener: Listener
    public let date: Date
    public let appName: String?
    public let appBundleID: String?
}

public struct TypingPlace: Sendable {
    public let appName: String?
    public let appBundleID: String?
    public let isPrivate: Task<Bool, Never>

    public init(appName: String? = nil, appBundleID: String? = nil, isPrivate: Task<Bool, Never> = Task { false }) {
        self.appName = appName
        self.appBundleID = appBundleID
        self.isPrivate = isPrivate
    }
}

@MainActor
@Observable
public final class DictationSession {
    public enum Phase: Equatable, Sendable {
        case idle
        case starting
        case listening
        case working
        case finished(Outcome)
    }

    public enum Outcome: Equatable, Sendable {
        case written(InsertionResult, usedBackup: Bool)
        case noSpeech
        case microphoneFailed
        case listenerFailed
        case cancelled
    }

    private struct Recorded {
        let samples: [Float]
        let options: DictationOptions
        var places: [TypingPlace]
        var wasWritten = false
    }

    public private(set) var phase = Phase.idle
    public private(set) var isHandsFree = false
    public private(set) var lastText: String?
    @ObservationIgnored public var onWrite: ((WrittenDictation) -> Void)?

    private let recorder: any Recording
    private let tinyASR: any SpeechEngine
    private let qwenCleo: any SpeechEngine
    private let inserter: any Inserting
    private let options: () -> DictationOptions
    private let place: () -> TypingPlace
    private let patience: Duration
    private let keepsLastFor: Duration
    private var current: DictationOptions?
    private var currentPlace = TypingPlace()
    private var startTask: Task<Bool, Never>?
    private var workTask: Task<Void, Never>?
    private var turn = 0
    private var recorded: Recorded?
    private var forgetting: Task<Void, Never>?
    private var offersUndo = false
    private var handOver: Task<Void, Never>?

    public init(
        recorder: any Recording,
        tinyASR: any SpeechEngine,
        qwenCleo: any SpeechEngine,
        inserter: any Inserting,
        patience: Duration = .seconds(8),
        keepsLastFor: Duration = .seconds(300),
        place: @escaping () -> TypingPlace = { TypingPlace() },
        options: @escaping () -> DictationOptions
    ) {
        self.recorder = recorder
        self.tinyASR = tinyASR
        self.qwenCleo = qwenCleo
        self.inserter = inserter
        self.patience = patience
        self.keepsLastFor = keepsLastFor
        self.options = options
        self.place = place
    }

    public var isBusy: Bool {
        switch phase {
        case .starting, .listening, .working: true
        case .idle, .finished: false
        }
    }

    public var canRetry: Bool { recorded != nil && !isBusy }

    @discardableResult
    public func begin(handsFree: Bool = false) -> Bool {
        guard !isBusy else { return false }
        let options = options()
        current = options
        offersUndo = false
        isHandsFree = handsFree
        phase = .starting
        inserter.rememberTarget()
        currentPlace = place()
        if options.listener == .qwenCleo {
            Task { [qwenCleo] in try? await qwenCleo.prepare() }
        }
        turn += 1
        let previous = workTask
        startTask = Task { [weak self, recorder, turn] in
            await previous?.value
            do {
                try await recorder.start()
                if self?.turn == turn, self?.phase == .starting { self?.phase = .listening }
                return true
            } catch {
                return false
            }
        }
        return true
    }

    public func lock() {
        guard phase == .starting || phase == .listening else { return }
        isHandsFree = true
        forget()
    }

    public func finish() {
        guard phase == .starting || phase == .listening, let options = current else { return }
        let started = startTask
        let place = currentPlace
        forget()
        phase = .working
        workTask = Task { [weak self, recorder] in
            guard await started?.value == true else {
                if Task.isCancelled { self?.phase = .idle } else { self?.end(.microphoneFailed) }
                return
            }
            let recording = Recorded(samples: await recorder.stop(), options: options, places: [place])
            self?.keep(recording)
            await self?.write(recording)
        }
    }

    public func cancel(offeringUndo: Bool = false) {
        switch phase {
        case .starting, .listening:
            let started = startTask
            let turn = turn
            let options = current
            let place = currentPlace
            if offeringUndo { forget() }
            phase = offeringUndo ? .finished(.cancelled) : .idle
            workTask = Task { [weak self, recorder] in
                guard await started?.value == true else { return }
                let samples = await recorder.stop()
                guard offeringUndo, let self, let options, self.turn == turn else { return }
                keep(Recorded(samples: samples, options: options, places: [place]))
            }
        case .working:
            offersUndo = offeringUndo
            workTask?.cancel()
        case .idle, .finished:
            break
        }
    }

    public func undo() {
        guard phase == .finished(.cancelled) else { return }
        rewrite()
    }

    public func retry() {
        guard canRetry else { return }
        inserter.rememberTarget()
        rewrite(options: options(), place: place())
    }

    private func rewrite(options: DictationOptions? = nil, place: TypingPlace? = nil) {
        let previous = workTask
        offersUndo = false
        isHandsFree = false
        phase = .working
        workTask = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            guard let recorded else {
                end(.noSpeech)
                return
            }
            let again = Recorded(
                samples: recorded.samples, options: options ?? recorded.options, places: recorded.places + [place].compactMap(\.self),
                wasWritten: recorded.wasWritten
            )
            keep(again)
            await write(again)
        }
    }

    private func keep(_ recording: Recorded) {
        recorded = recording
        forgetting?.cancel()
        forgetting = Task { [weak self, keepsLastFor] in
            try? await Task.sleep(for: keepsLastFor)
            guard !Task.isCancelled else { return }
            self?.forget()
        }
    }

    private func forget() {
        forgetting?.cancel()
        forgetting = nil
        recorded = nil
        lastText = nil
    }

    public func dismiss() {
        if case .finished = phase { phase = .idle }
    }

    public func waitUntilDone() async {
        await workTask?.value
        await handOver?.value
    }

    private func write(_ recording: Recorded) async {
        let options = recording.options
        let result = await transcribe(recording.samples, options: options)
        guard !Task.isCancelled else {
            if offersUndo { end(.cancelled) } else { phase = .idle }
            return
        }
        switch result {
        case let .heard(transcript, usedBackup):
            let text = options.cleanup.clean(transcript)
            guard !text.isEmpty else {
                end(.noSpeech)
                return
            }
            lastText = text
            let insertion = recording.wasWritten ? .refused : await inserter.insert(text)
            recorded?.wasWritten = true
            end(.written(insertion, usedBackup: usedBackup))
            handOver(text, heard: transcript, listener: usedBackup ? .tinyASR : options.listener, places: recording.places)
        case .silence:
            end(.noSpeech)
        case .failed:
            end(.listenerFailed)
        }
    }

    private func handOver(_ text: String, heard: String, listener: Listener, places: [TypingPlace]) {
        let written = WrittenDictation(
            text: text, heard: heard, listener: listener, date: .now, appName: places.last?.appName, appBundleID: places.last?.appBundleID
        )
        let all = places + [place()]
        let previous = handOver
        handOver = Task { [weak self] in
            await previous?.value
            for place in all where await place.isPrivate.value { return }
            self?.onWrite?(written)
        }
    }

    private enum Transcription {
        case heard(String, usedBackup: Bool)
        case silence
        case failed
    }

    private func transcribe(_ samples: [Float], options: DictationOptions) async -> Transcription {
        let quick = try? await tinyASR.transcribe(samples, language: options.language)
        if quick?.isEmpty == true { return .silence }
        guard options.listener == .qwenCleo, !Task.isCancelled else {
            return quick.map { .heard($0, usedBackup: false) } ?? .failed
        }
        let allowance = patience + .milliseconds(samples.count * 300 / Audio.sampleRate)
        if let text = await withinTime(allowance, { [qwenCleo] in
            try await qwenCleo.transcribe(samples, language: options.language)
        }), !text.isEmpty {
            return .heard(text, usedBackup: false)
        }
        return quick.map { .heard($0, usedBackup: true) } ?? .failed
    }

    private func withinTime(_ limit: Duration, _ work: @escaping @Sendable () async throws -> String) async -> String? {
        await withTaskGroup(of: String?.self) { group in
            group.addTask { try? await work() }
            group.addTask {
                try? await Task.sleep(for: limit)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    private func end(_ outcome: Outcome) {
        phase = .finished(outcome)
    }
}
