import EhkiCore
import Foundation
import Observation

@MainActor
public protocol Capturing: AnyObject {
    var isReady: Bool { get }
    var onAudio: (([Float]) -> Void)? { get set }
    var onEnded: (() -> Void)? { get set }
    func start()
    func stop()
    func rebuild()
}

public struct Field: Equatable, Sendable {
    public let document: UUID?
    public let changes: Int

    public init(document: UUID?, changes: Int) {
        self.document = document
        self.changes = changes
    }

    public static func == (one: Field, other: Field) -> Bool {
        one.document == nil && other.document == nil ? one.changes == other.changes : one.document == other.document
    }
}

@MainActor
@Observable
public final class SpeakFlow {
    public enum Problem: Equatable, Sendable {
        case needsFullAccess
        case needsMicrophone
        case cannotStart
        case nothingHeard
        case listenerFailed
    }

    public enum Phase: Equatable, Sendable {
        case ready
        case starting
        case listening
        case writing
        case failed(Problem)
    }

    public struct Limits: Sendable {
        public var start = Duration.seconds(4)
        public var page = Duration.seconds(3)
        public var longest = 300.0
        public var leastMemory = 20.0

        public init() {}
    }

    public private(set) var phase = Phase.ready
    public private(set) var offer: SaidInKeyboard?
    public private(set) var level = 0.0
    public private(set) var seconds = 0.0
    public var isBusy: Bool { [.starting, .listening, .writing].contains(phase) }

    @ObservationIgnored public var insert: (String) -> Void = { _ in }
    @ObservationIgnored public var field: () -> Field = { Field(document: nil, changes: 0) }
    @ObservationIgnored public var onHeardFirst: () -> Void = {}
    @ObservationIgnored public var onSaid: (SaidInKeyboard) -> Void = { _ in }
    @ObservationIgnored public var onOffer: (SaidInKeyboard?) -> Void = { _ in }
    @ObservationIgnored public var onChange: () -> Void = {}
    @ObservationIgnored public var freeMemory: () -> Double? = { nil }

    private static let tries = 2
    @ObservationIgnored private let capture: any Capturing
    @ObservationIgnored private let listener: any LiveListening
    @ObservationIgnored private let limits: Limits
    @ObservationIgnored private var language = SpokenLanguage.arabic
    @ObservationIgnored private var cleanup: () -> Cleanup = { Cleanup(words: WordList(own: [], builtIn: [])) }
    @ObservationIgnored private var start = Field(document: nil, changes: 0)
    @ObservationIgnored private var isShown = true
    @ObservationIgnored private var attempt = 0
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var early: [[Float]]? = []
    @ObservationIgnored private var loading: Task<Bool, Never>?
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var work: Task<Void, Never>?

    public init(capture: any Capturing, listener: any LiveListening, limits: Limits = Limits()) {
        self.capture = capture
        self.listener = listener
        self.limits = limits
        capture.onAudio = { [weak self] in self?.hear($0) }
        capture.onEnded = { [weak self] in self?.captureEnded() }
    }

    public func speak(_ language: SpokenLanguage, hasFullAccess: Bool, hasMicrophone: Bool, cleanup: @escaping () -> Cleanup) {
        guard !isBusy else { return }
        guard hasFullAccess else { return show(.failed(.needsFullAccess)) }
        guard hasMicrophone else { return show(.failed(.needsMicrophone)) }
        self.language = language
        self.cleanup = cleanup
        start = field()
        attempt = 0
        turn += 1
        seconds = 0
        level = 0
        early = []
        let previous = work
        loading = Task { [listener] in
            await previous?.value
            return (try? await listener.begin(language)) != nil
        }
        Task { [weak self, turn, loading] in
            guard await loading?.value == true else {
                if let self, self.turn == turn, isListening { fail(.listenerFailed) }
                return
            }
            if let self, self.turn == turn { release() }
        }
        show(.starting)
        tryToStart()
    }

    public func finish() {
        guard isListening else { return }
        guard phase == .listening else { return cancel() }
        capture.stop()
        write()
    }

    public func cancel() {
        guard isBusy else { return }
        if isListening { capture.stop() }
        leave()
        show(.ready)
    }

    public func hide() {
        isShown = false
        switch phase {
        case .listening: finish()
        case .starting: cancel()
        default: break
        }
    }

    public func appear(with kept: SaidInKeyboard?) {
        isShown = true
        if offer == nil { offer = kept }
        if case .failed = phase { phase = .ready }
        onChange()
    }

    public func takeOffer() {
        guard let offer, !isBusy else { return }
        setOffer(nil)
        insert(offer.text)
    }

    public func dismissOffer() { setOffer(nil) }

    public func dismissProblem() {
        if case .failed = phase { show(.ready) }
    }

    public func memoryIsLow() {
        if phase == .listening { finish() } else if !isBusy { Task { [listener] in await listener.unload() } }
    }

    public func waitUntilDone() async {
        await work?.value
    }

    private var isListening: Bool { phase == .starting || phase == .listening }

    private func show(_ phase: Phase) {
        self.phase = phase
        onChange()
    }

    private func tryToStart() {
        attempt += 1
        watching?.cancel()
        watching = Task { [weak self, limits, turn, attempt] in
            let pageLimit = ContinuousClock.now + limits.page
            while let self, !capture.isReady, ContinuousClock.now < pageLimit {
                try? await Task.sleep(for: .milliseconds(20))
                guard !Task.isCancelled else { return }
            }
            guard let self, self.turn == turn, phase == .starting else { return }
            guard capture.isReady else { return startFailed() }
            capture.start()
            try? await Task.sleep(for: limits.start)
            guard !Task.isCancelled, self.turn == turn, self.attempt == attempt, phase == .starting else { return }
            startFailed()
        }
    }

    private func startFailed() {
        capture.stop()
        capture.rebuild()
        if attempt < Self.tries { tryToStart() } else { fail(.cannotStart) }
    }

    private func captureEnded() {
        switch phase {
        case .starting: startFailed()
        case .listening:
            write()
            capture.rebuild()
        default: break
        }
    }

    private func hear(_ samples: [Float]) {
        guard isListening, !samples.isEmpty else { return }
        if phase == .starting {
            watching?.cancel()
            phase = .listening
            onHeardFirst()
        }
        if early != nil { early?.append(samples) } else { listener.push(samples) }
        let loudness = (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
        level = max(min(1, Double(loudness) * 6), level * 0.8)
        seconds += Double(samples.count) / Double(Audio.sampleRate)
        onChange()
        if seconds >= limits.longest || freeMemory().map({ $0 < limits.leastMemory }) == true { finish() }
    }

    private func release() {
        early?.forEach(listener.push)
        early = nil
    }

    private func leave() {
        turn += 1
        watching?.cancel()
        early = nil
        let (loading, listener) = (loading, listener)
        let previous = work
        work = Task {
            await previous?.value
            _ = await loading?.value
            await listener.drop()
        }
    }

    private func fail(_ problem: Problem) {
        capture.stop()
        leave()
        show(.failed(problem))
    }

    private func write() {
        watching?.cancel()
        show(.writing)
        let (turn, began, spoke) = (turn, ContinuousClock.now, seconds)
        work = Task { [listener, loading] in
            guard await loading?.value == true else { return answer(turn, nil, began, spoke) }
            if self.turn == turn { release() }
            answer(turn, try? await listener.finish(), began, spoke)
        }
    }

    private func answer(_ turn: Int, _ heard: String?, _ began: ContinuousClock.Instant, _ spoke: Double) {
        guard self.turn == turn, phase == .writing else { return }
        guard let heard else { return show(.failed(.listenerFailed)) }
        let text = cleanup().clean(heard)
        guard !text.isEmpty else { return show(.failed(.nothingHeard)) }
        let said = SaidInKeyboard(
            text: text, heard: heard, speakingTime: spoke, waitingTime: began.duration(to: .now) / .seconds(1)
        )
        onSaid(said)
        if isShown, field() == start {
            insert(text)
        } else {
            setOffer(said)
        }
        show(.ready)
    }

    private func setOffer(_ said: SaidInKeyboard?) {
        offer = said
        onOffer(said)
        onChange()
    }
}
