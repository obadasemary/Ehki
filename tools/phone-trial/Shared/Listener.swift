import AVFoundation
import Foundation
import Speech

protocol Listener: AnyObject {
    func begin() async throws
    func push(_ samples: [Float])
    func finish() async throws -> String
    func unload() async
}

struct Failure: Error, CustomStringConvertible {
    let description: String
}

struct Variant {
    var name: String
    var paragraphs = true
    var beam: UInt32 = 4
    var cut = Int.max

    static let tiny = Variant(name: "tiny")
    static let slim = Variant(name: "tinySlim", paragraphs: false, cut: 6 * 16000)
}

final class TinyListener: Listener {
    private struct Piece: Decodable {
        let text: String
        let join: Bool?
    }

    private let queue = DispatchQueue(label: "trial.tiny", qos: .userInitiated)
    private let variant: Variant
    private var model: OpaquePointer?
    private var file: OpaquePointer?
    private var text = ""
    private var fed = 0
    private var loud: Float = 0
    private var quiet = 0

    init(_ variant: Variant) {
        self.variant = variant
    }

    deinit {
        tinyasr_file_free(file)
        tinyasr_free(model)
    }

    private static var models: URL {
        if Bundle.main.bundleURL.pathExtension == "appex" { return Bundle.main.bundleURL }
        return Bundle.main.builtInPlugInsURL!.appending(path: "EhkiTrialKeyboard.appex")
    }

    private static func message(_ buffer: [CChar]) -> String {
        String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    private func run<T>(_ work: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { next in
            queue.async { next.resume(with: Result { try work() }) }
        }
    }

    private func load() throws {
        guard model == nil else { return }
        var error = [CChar](repeating: 0, count: 1024)
        let started = Date()
        guard let loaded = tinyasr_load_file(Self.models.appending(path: "ar.tzf").path, Self.models.appending(path: "silero_vad.onnx").path, &error, error.count) else {
            throw Failure(description: Self.message(error))
        }
        if variant.paragraphs, tinyasr_set_para_file(loaded, Self.models.appending(path: "tinypar.tpar").path, &error, error.count) != 1 {
            tinyasr_free(loaded)
            throw Failure(description: Self.message(error))
        }
        var cores: Int32 = 1
        var size = MemoryLayout<Int32>.size
        sysctlbyname("hw.perflevel0.physicalcpu", &cores, &size, nil, 0)
        let threads = UInt32(max(cores, 1))
        tinyasr_set_threads(loaded, threads)
        model = loaded
        Journal.shared.add(String(format: "loaded %@ threads=%d ms=%.0f ", variant.name, threads, Date().timeIntervalSince(started) * 1000) + Memory.read().line)
    }

    func begin() async throws {
        try await run { [self] in
            try load()
            text = ""
            try open()
        }
    }

    private func open() throws {
        close()
        fed = 0
        quiet = 0
        var error = [CChar](repeating: 0, count: 1024)
        file = tinyasr_file_new(model, "ar", variant.beam, &error, error.count)
        guard file != nil else { throw Failure(description: Self.message(error)) }
    }

    private func close() {
        guard let file else { return }
        tinyasr_file_free(file)
        self.file = nil
        malloc_zone_pressure_relief(nil, 0)
    }

    func push(_ samples: [Float]) {
        queue.async { [self] in
            guard let file else { return }
            samples.withUnsafeBufferPointer { tinyasr_file_push(file, $0.baseAddress, $0.count) }
            drain()
            fed += samples.count
            let level = (samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1))).squareRoot()
            loud = max(loud * 0.999, level)
            quiet = level < loud * 0.1 ? quiet + samples.count : 0
            if fed >= variant.cut, quiet >= 4000 || fed / 2 >= variant.cut {
                tinyasr_file_finish(file)
                drain()
                try? open()
            }
        }
    }

    private func drain() {
        while let json = tinyasr_file_next(file) {
            guard let pieces = try? JSONDecoder().decode([Piece].self, from: Data(bytes: json, count: strlen(json))) else { continue }
            for piece in pieces {
                if !text.isEmpty, piece.join != true, text.last != "\n" { text += " " }
                text += piece.text
            }
        }
    }

    func finish() async throws -> String {
        try await run { [self] in
            guard let file else { return "" }
            tinyasr_file_finish(file)
            drain()
            close()
            defer { text = "" }
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    func unload() async {
        try? await run { [self] in
            close()
            tinyasr_free(model)
            model = nil
            malloc_zone_pressure_relief(nil, 0)
        }
    }
}

enum AppleArabic {
    static func modules() async -> [(name: String, locale: Locale, module: any SpeechModule)] {
        var found: [(name: String, locale: Locale, module: any SpeechModule)] = []
        func best(_ locales: [Locale]) -> Locale? {
            let arabic = locales.filter { $0.language.languageCode?.identifier == "ar" }
            for region in ["EG", "SA", "AE"] {
                if let match = arabic.first(where: { $0.region?.identifier == region }) { return match }
            }
            return arabic.first
        }
        if SpeechTranscriber.isAvailable, let locale = best(await SpeechTranscriber.supportedLocales) {
            found.append(("speech", locale, SpeechTranscriber(locale: locale, preset: .transcription)))
        }
        if let locale = best(await DictationTranscriber.supportedLocales) {
            found.append(("dictation", locale, DictationTranscriber(locale: locale, preset: .longDictation)))
        }
        return found
    }

    static func installed() async -> (name: String, locale: Locale, module: any SpeechModule)? {
        let ready = await SpeechTranscriber.installedLocales + DictationTranscriber.installedLocales
        for choice in await modules() {
            if await AssetInventory.status(forModules: [choice.module]) == .installed { return choice }
            guard ready.contains(where: { $0.identifier == choice.locale.identifier }) else { continue }
            _ = try? await AssetInventory.reserve(locale: choice.locale)
            if await AssetInventory.status(forModules: [choice.module]) == .installed { return choice }
        }
        return nil
    }

    static func describe() async -> String {
        var lines = ["apple speechAvailable=\(SpeechTranscriber.isAvailable)"]
        func arabic(_ locales: [Locale]) -> String {
            locales.map { $0.identifier }.filter { $0.hasPrefix("ar") }.sorted().joined(separator: ",")
        }
        lines.append("apple speech supported=\(arabic(await SpeechTranscriber.supportedLocales)) installed=\(arabic(await SpeechTranscriber.installedLocales))")
        lines.append("apple dictation supported=\(arabic(await DictationTranscriber.supportedLocales)) installed=\(arabic(await DictationTranscriber.installedLocales))")
        for choice in await modules() {
            lines.append("apple \(choice.name) \(choice.locale.identifier) status=\(await AssetInventory.status(forModules: [choice.module]))")
        }
        return lines.joined(separator: "\n")
    }
}

final class AppleListener: Listener {
    private let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!
    private let queue = DispatchQueue(label: "trial.apple", qos: .userInitiated)
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var converter: AnalyzerInputConverter?
    private var analyzer: SpeechAnalyzer?
    private var reading: Task<String, Error>?

    func begin() async throws {
        guard let choice = await AppleArabic.installed() else { throw Failure(description: "apple Arabic not installed") }
        let analyzer = SpeechAnalyzer(modules: [choice.module])
        guard let wanted = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [choice.module]) else { throw Failure(description: "apple no format") }
        converter = AnalyzerInputConverter(analyzerFormat: wanted)
        let (stream, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
        input = continuation
        self.analyzer = analyzer
        reading = Task {
            var text = ""
            if let module = choice.module as? SpeechTranscriber {
                for try await result in module.results where result.isFinal { text += String(result.text.characters) }
            } else if let module = choice.module as? DictationTranscriber {
                for try await result in module.results where result.isFinal { text += String(result.text.characters) }
            }
            return text
        }
        try await analyzer.start(inputSequence: stream)
    }

    func push(_ samples: [Float]) {
        queue.async { [self] in
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
            buffer.frameLength = AVAudioFrameCount(samples.count)
            samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: $0.count) }
            for item in (try? converter?.convert(buffer, at: nil)) ?? [] { input?.yield(item) }
        }
    }

    func finish() async throws -> String {
        await withCheckedContinuation { next in
            queue.async { [self] in
                for item in (try? converter?.flush()) ?? [] { input?.yield(item) }
                input?.finish()
                next.resume()
            }
        }
        try await analyzer?.finalizeAndFinishThroughEndOfInput()
        let text = try await reading?.value ?? ""
        await unload()
        return text
    }

    func unload() async {
        reading?.cancel()
        reading = nil
        analyzer = nil
        converter = nil
        input = nil
    }
}

func makeListener(_ name: String) -> Listener? {
    switch name {
    case "tiny": return TinyListener(.tiny)
    case "tinySlim": return TinyListener(.slim)
    case "apple": return AppleListener()
    default: return nil
    }
}

final class Clip {
    private let handle: FileHandle
    private var left: Int

    init?(_ name: String, seconds: Int) {
        let folder = Bundle.main.bundleURL.pathExtension == "appex" ? Bundle.main.bundleURL : Bundle.main.builtInPlugInsURL!.appending(path: "EhkiTrialKeyboard.appex")
        guard let handle = try? FileHandle(forReadingFrom: folder.appending(path: name + ".wav")),
              let head = try? handle.read(upToCount: 8192), let mark = head.range(of: Data("data".utf8)) else { return nil }
        try? handle.seek(toOffset: UInt64(mark.upperBound + 4))
        self.handle = handle
        left = seconds * 16000
    }

    func read(_ count: Int) -> [Float]? {
        let wanted = min(count, left)
        guard wanted > 0, let data = try? handle.read(upToCount: wanted * 2), !data.isEmpty else { return nil }
        left -= data.count / 2
        return data.withUnsafeBytes { $0.bindMemory(to: Int16.self).map { Float($0) / 32768 } }
    }
}
