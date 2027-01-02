import CTranscribe
import EhkiCore

public final class SpeechModel: SpeechModeling {
    public enum Place: Sendable {
        case best
        case graphicsOnly
    }

    private final class Stopper {
        let shouldStop: @Sendable () -> Bool
        init(_ shouldStop: @escaping @Sendable () -> Bool) { self.shouldStop = shouldStop }
    }

    private let session: OpaquePointer

    public init?(path: String, on place: Place = .best) {
        var session: OpaquePointer?
        let status = switch place {
        case .best: transcribe_open(path, nil, nil, &session)
        case .graphicsOnly: Self.openOnGraphics(path, &session)
        }
        guard status == TRANSCRIBE_OK, let session else { return nil }
        self.session = session
    }

    deinit { transcribe_session_free(session) }

    private static func openOnGraphics(_ path: String, _ session: inout OpaquePointer?) -> transcribe_status {
        var settings = transcribe_model_load_params()
        transcribe_model_load_params_init(&settings)
        settings.backend = TRANSCRIBE_BACKEND_METAL
        return transcribe_open(path, &settings, nil, &session)
    }

    public static func silence() {
        transcribe_log_set({ _, _, _ in }, nil)
    }

    public func warmUp() {
        var settings = transcribe_run_params()
        transcribe_run_params_init(&settings)
        _ = run([Float](repeating: 0, count: 16_000), "ar", &settings)
    }

    public func run(_ samples: [Float], _ language: String?) -> (status: Int32, text: String) {
        var settings = transcribe_run_params()
        transcribe_run_params_init(&settings)
        settings.timestamps = TRANSCRIBE_TIMESTAMPS_NONE
        let status = run(samples, language, &settings)
        let hasText = status == TRANSCRIBE_OK || Self.isCutShort(status)
        return (Int32(status.rawValue), hasText ? String(cString: transcribe_full_text(session)) : "")
    }

    public func hear(_ samples: [Float], language: SpokenLanguage, shouldStop: @escaping @Sendable () -> Bool) -> HeardSpeech? {
        let stopper = Stopper(shouldStop)
        return withExtendedLifetime(stopper) {
            transcribe_set_abort_callback(
                session, { Unmanaged<Stopper>.fromOpaque($0!).takeUnretainedValue().shouldStop() }, Unmanaged.passUnretained(stopper).toOpaque()
            )
            defer { transcribe_set_abort_callback(session, nil, nil) }
            let code: String? = switch language {
            case .automatic: nil
            case .arabic: "ar"
            case .english: "en"
            }
            let heard = run(samples, code)
            let status = transcribe_status(rawValue: .init(heard.status))
            guard status == TRANSCRIBE_OK || Self.isCutShort(status) else { return nil }
            return HeardSpeech(text: heard.text, isComplete: status == TRANSCRIBE_OK)
        }
    }

    private static func isCutShort(_ status: transcribe_status) -> Bool {
        status == TRANSCRIBE_ERR_OUTPUT_TRUNCATED || status == TRANSCRIBE_ERR_OUTPUT_REPETITION
    }

    private func run(_ samples: [Float], _ language: String?, _ settings: inout transcribe_run_params) -> transcribe_status {
        guard let language else { return transcribe_run(session, samples, Int32(samples.count), &settings) }
        return language.withCString {
            settings.language = $0
            return transcribe_run(session, samples, Int32(samples.count), &settings)
        }
    }
}
