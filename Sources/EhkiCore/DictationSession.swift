import Foundation
import Observation

public protocol Recording: Sendable {
    func start() async throws
    func stop() async -> [Float]
    func untilInterrupted() async
}

extension Recording {
    public func untilInterrupted() async {
        for await _ in AsyncStream(Void.self, { _ in }) {}
    }
}

public enum InsertionResult: Equatable, Sendable {
    case inserted
    case pasted
    case refused
    case unconfirmed
}

@MainActor
public protocol Inserting: AnyObject {
    var lastPlace: TypingPlace { get }
    func rememberTarget()
    func insert(_ text: String) async -> InsertionResult
    func waitUntilDone() async
}

extension Inserting {
    public func waitUntilDone() async {}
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

public struct TypingSpot: Equatable, Sendable {
    public let caret: CGRect?
    public let field: CGRect?
    public let window: CGRect?

    public init(caret: CGRect? = nil, field: CGRect? = nil, window: CGRect? = nil) {
        self.caret = caret
        self.field = field
        self.window = window
    }
}

public struct TypingPlace: Sendable {
    public let appName: String?
    public let appBundleID: String?
    public let isPrivate: Bool
    public let takesText: Bool
    public let spot: TypingSpot?

    public init(
        appName: String? = nil, appBundleID: String? = nil, isPrivate: Bool = false, takesText: Bool = true, spot: TypingSpot? = nil
    ) {
        self.appName = appName
        self.appBundleID = appBundleID
        self.isPrivate = isPrivate
        self.takesText = takesText
        self.spot = spot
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

    private struct Recorded: Sendable {
        let samples: [Float]
        let options: DictationOptions
        var places: [TypingPlace]
        var mayHaveLanded = false
        var wasHandedOver = false
    }

    public private(set) var phase = Phase.idle { didSet { onPhase?(phase) } }
    public private(set) var isHandsFree = false
    public private(set) var lastText: String?
    public private(set) var listener = Listener.tinyASR
    @ObservationIgnored public var onWrite: ((WrittenDictation) -> Void)?
    @ObservationIgnored public var onPhase: ((Phase) -> Void)?

    private let recorder: any Recording
    private let tinyASR: any SpeechEngine
    private let large: [Listener: any SpeechEngine]
    private let inserter: any Inserting
    private let options: () -> DictationOptions
    private let patience: Duration
    private let keepsLastFor: Duration
    private var current: DictationOptions?
    public private(set) var currentPlace = TypingPlace()
    private var startTask: Task<Bool, Never>?
    private var recordingTask: Task<Recorded?, Never>?
    private var workTask: Task<Void, Never>?
    private var watchTask: Task<Void, Never>?
    private var turn = 0
    private var work = 0
    private var isInserting = false
    private var loads = 0
    private var recorded: Recorded?
    private var forgetting: Task<Void, Never>?

    public init(
        recorder: any Recording,
        tinyASR: any SpeechEngine,
        large: [Listener: any SpeechEngine],
        inserter: any Inserting,
        patience: Duration = .seconds(8),
        keepsLastFor: Duration = .seconds(300),
        options: @escaping () -> DictationOptions
    ) {
        self.recorder = recorder
        self.tinyASR = tinyASR
        self.large = large
        self.inserter = inserter
        self.patience = patience
        self.keepsLastFor = keepsLastFor
        self.options = options
    }

    public var isBusy: Bool { isListening || phase == .working }

    public var isListening: Bool { phase == .starting || phase == .listening }

    public var isListenerLoading: Bool { loads > 0 }

    public var canRetry: Bool { recorded != nil && !isBusy }

    @discardableResult
    public func begin(handsFree: Bool = false) -> Bool {
        guard !isBusy else { return false }
        let options = options()
        current = options
        isHandsFree = handsFree
        inserter.rememberTarget()
        currentPlace = inserter.lastPlace
        phase = .starting
        prepare(options)
        turn += 1
        let previous = recordingTask
        startTask = Task { [weak self, recorder, turn] in
            _ = await previous?.value
            do {
                try await recorder.start()
                self?.didStart(turn)
                return true
            } catch {
                if let self, self.turn == turn, phase == .starting { end(.microphoneFailed) }
                return false
            }
        }
        return true
    }

    private func prepare(_ options: DictationOptions) {
        listener = options.listener
        guard let engine = large[options.listener] else { return }
        loads += 1
        Task { [weak self] in
            try? await engine.prepare()
            self?.loads -= 1
        }
    }

    private func didStart(_ turn: Int) {
        guard self.turn == turn, phase == .starting else { return }
        phase = .listening
        watchTask = Task { [weak self, recorder] in
            await recorder.untilInterrupted()
            guard !Task.isCancelled, let self, self.turn == turn else { return }
            finish()
        }
    }

    public func lock() {
        guard isListening else { return }
        isHandsFree = true
        forget()
    }

    public func finish() {
        guard isListening, let options = current else { return }
        forget()
        let recording = stopRecording(options, keeps: true)
        startWork { session, id in
            guard let recorded = await recording.value else {
                if session.work == id { session.end(.microphoneFailed) }
                return
            }
            await session.write(recorded, id)
        }
    }

    public func cancel(offeringUndo: Bool = false) {
        switch phase {
        case .starting, .listening:
            guard let options = current else { return }
            if offeringUndo { forget() }
            _ = stopRecording(options, keeps: offeringUndo)
        case .working:
            guard !isInserting else { return }
            work += 1
            workTask?.cancel()
        case .idle, .finished:
            return
        }
        phase = offeringUndo ? .finished(.cancelled) : .idle
    }

    private func stopRecording(_ options: DictationOptions, keeps: Bool) -> Task<Recorded?, Never> {
        watchTask?.cancel()
        let task = Task { [weak self, recorder, startTask, turn, currentPlace] () -> Recorded? in
            guard await startTask?.value == true else { return nil }
            let recording = Recorded(samples: await recorder.stop(), options: options, places: [currentPlace])
            if keeps, let self, self.turn == turn { keep(recording) }
            return recording
        }
        recordingTask = task
        return task
    }

    private func startWork(_ body: @escaping @MainActor (DictationSession, Int) async -> Void) {
        work += 1
        phase = .working
        workTask = Task { [weak self, work] in
            guard let self else { return }
            await body(self, work)
        }
    }

    public func undo() {
        guard phase == .finished(.cancelled) else { return }
        rewrite()
    }

    public func retry() {
        guard canRetry else { return }
        inserter.rememberTarget()
        currentPlace = inserter.lastPlace
        let options = options()
        prepare(options)
        rewrite(options: options, place: inserter.lastPlace)
    }

    private func rewrite(options: DictationOptions? = nil, place: TypingPlace? = nil) {
        let recording = recordingTask
        isHandsFree = false
        startWork { session, id in
            _ = await recording?.value
            guard session.work == id else { return }
            guard let recorded = session.recorded else {
                session.end(.noSpeech)
                return
            }
            let again = Recorded(
                samples: recorded.samples, options: options ?? recorded.options, places: recorded.places + [place].compactMap(\.self),
                mayHaveLanded: recorded.mayHaveLanded, wasHandedOver: recorded.wasHandedOver
            )
            session.keep(again)
            await session.write(again, id)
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
        _ = await recordingTask?.value
        await workTask?.value
    }

    private func write(_ recording: Recorded, _ id: Int) async {
        guard work == id else { return }
        let options = recording.options
        listener = options.listener
        let result = await transcribe(recording.samples, options: options)
        guard work == id else { return }
        switch result {
        case let .heard(transcript, usedBackup):
            let text = options.cleanup.clean(transcript)
            guard !text.isEmpty else {
                end(.noSpeech)
                return
            }
            lastText = text
            var places = recording.places
            var insertion = InsertionResult.refused
            if !recording.mayHaveLanded {
                isInserting = true
                insertion = await inserter.insert(text)
                isInserting = false
                places.append(inserter.lastPlace)
                recorded?.mayHaveLanded = insertion != .refused
            }
            recorded?.wasHandedOver = true
            end(.written(insertion, usedBackup: usedBackup))
            guard !recording.wasHandedOver, !places.contains(where: \.isPrivate) else { return }
            let target = recording.places.last { $0.takesText } ?? places.last
            onWrite?(WrittenDictation(
                text: text, heard: transcript, listener: usedBackup ? .tinyASR : options.listener, date: .now, appName: target?.appName,
                appBundleID: target?.appBundleID
            ))
        case .silence:
            end(.noSpeech)
        case .failed:
            end(.listenerFailed)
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
        guard options.listener != .tinyASR, !Task.isCancelled else {
            return quick.map { .heard($0, usedBackup: false) } ?? .failed
        }
        let allowance = patience + .milliseconds(samples.count * 300 / Audio.sampleRate)
        let isArabic = quick.map(TextDirection.init) == .rightToLeft
        let language = options.language == .automatic && isArabic ? .arabic : options.language
        if let engine = large[options.listener], let text = await withinTime(allowance, {
            try await engine.transcribe(samples, language: language)
        }), !text.isEmpty {
            return .heard(text, usedBackup: false)
        }
        return quick.map { .heard($0, usedBackup: true) } ?? .failed
    }

    private func withinTime(_ limit: Duration, _ work: @escaping @Sendable () async throws -> String) async -> String? {
        let (answers, answer) = AsyncStream.makeStream(of: String?.self)
        let asking = Task { answer.yield(try? await work()) }
        let waiting = Task {
            try? await Task.sleep(for: limit)
            answer.yield(nil)
        }
        defer {
            asking.cancel()
            waiting.cancel()
        }
        for await first in answers { return first }
        return nil
    }

    private func end(_ outcome: Outcome) {
        phase = .finished(outcome)
    }
}
