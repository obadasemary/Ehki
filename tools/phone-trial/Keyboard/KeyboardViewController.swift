import AVFoundation
import UIKit

@objc(KeyboardViewController)
final class KeyboardViewController: UIInputViewController {
    private static let places = ["Notes", "Messages", "Safari", "شات تاني"]
    private static let startsPerPlace = 13
    private let capture = WebCapture()
    private let speakButton = UIButton(type: .system)
    private let startsButton = UIButton(type: .system)
    private let globe = UIButton(type: .system)
    private let hint = UILabel()
    private let memory = UILabel()
    private var ticker: Timer?
    private static var shared: (name: String, listener: Listener)?
    private var listener: Listener? { Self.shared?.listener }
    private var listenerName: String { Self.shared?.name ?? "none" }
    private var busy = false
    private var hidden = false
    private var viaApp = false
    private var tapped = Date()
    private var samples = 0
    private var firstAudio = 0.0
    private var doneAt = Date()
    private var begun: Task<Void, Error>?
    private var early: [[Float]] = []
    private var open = false

    override func viewDidLoad() {
        super.viewDidLoad()
        Journal.shared.add("keyboard open fullAccess=\(hasFullAccess) " + Memory.read().line)
        buildView()
        capture.onReady = { [weak self] in
            Journal.shared.add("page ready " + Memory.read().line)
            self?.render()
        }
        capture.attach(to: view)
        Signal.listen(Signal.ready) { [weak self] in self?.receive() }
        render()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        tick()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        ticker?.invalidate()
        if capture.capturing {
            Journal.shared.add("keyboard hidden while listening")
            capture.stop()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if hidden { capture.rebuild() }
        hidden = false
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        hidden = true
        capture.tearDown()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        Journal.shared.add("memory warning " + Memory.read().line)
    }

    private var place: Int { min(Int(Store.get("place") ?? "0") ?? 0, Self.places.count) }

    private var sessionSeconds: Int? {
        guard let parts = Store.get("session")?.split(separator: " ").compactMap({ Double($0) }), parts.count == 2,
              Date().timeIntervalSince1970 - parts[1] < 8 else { return nil }
        return Int(parts[0])
    }

    private func tick() {
        let now = Memory.read()
        memory.text = String(format: "RAM %.0f MB · free %.0f · %@", now.used, now.free, Store.get("live") ?? "-")
        Store.set("pulse", "\(Date().timeIntervalSince1970)")
        if !busy {
            render()
            runCommand()
        }
    }

    private func runCommand() {
        guard capture.ready, let command = Store.get("command"), !command.isEmpty else { return }
        Store.set("command", "")
        let parts = command.split(separator: " ").map(String.init)
        guard parts.count == 2 else { return }
        busy = true
        render()
        Task { await clips(id: parts[0], name: parts[1]) }
    }

    private func clips(id: String, name: String) async {
        Journal.shared.add("run \(id) \(name) start " + Memory.read().line)
        Probe.shared.start()
        await Self.shared?.listener.unload()
        Self.shared = nil
        guard let listener = makeListener(name) else { return }
        var failed = false
        var worstPeak = 0.0
        var leastFree = Double.infinity
        let plan: [(Int, Double)] = Array(repeating: [(10, 8), (10, 8), (10, 8), (60, 8)], count: 5).flatMap { $0 } + [(10, 1), (10, 1), (10, 1)]
        for (index, step) in plan.enumerated() {
            hint.text = "اختبار الذاكرة \(index + 1) من \(plan.count)، سيبه يخلص"
            Probe.shared.mark("clip \(index + 1) \(step.0)s")
            Journal.shared.note("clip \(index + 1) \(step.0)s started")
            do {
                try await listener.begin()
                guard let clip = Clip(step.0 == 60 ? "dense" : "long", seconds: step.0) else { throw Failure(description: "no clip") }
                await withCheckedContinuation { next in
                    capture.onAudio = { zeros in
                        if let speech = clip.read(zeros.count) { listener.push(speech) }
                    }
                    capture.onEnded = { _ in next.resume() }
                    capture.startWithoutMicrophone(seconds: step.0, speed: step.1)
                }
                let done = Date()
                let text = try await listener.finish()
                let wait = Date().timeIntervalSince(done) * 1000
                let result = Probe.shared.result()
                worstPeak = max(worstPeak, result.peak)
                leastFree = min(leastFree, result.free)
                Journal.shared.add(String(format: "clip %d %ds x%.0f doneToText=%.0fms chars=%d peak=%.1f minFree=%.1f ", index + 1, step.0, step.1, wait, text.count, result.peak, result.free) + result.heap)
            } catch {
                failed = true
                Journal.shared.add("clip \(index + 1) failed \(error)")
                break
            }
        }
        await listener.unload()
        Probe.shared.stop()
        let passed = !failed && leastFree >= 30
        Journal.shared.add(String(format: "run %@ %@ end passed=%@ peak=%.1f minFree=%.1f ", id, name, passed ? "yes" : "no", worstPeak, leastFree) + Memory.read().line)
        Store.set("result", "\(id) \(passed ? "passed" : "low")")
        busy = false
        render()
    }

    @objc private func speakTapped() {
        if viaApp { return finishViaApp() }
        if busy { return finishSpeaking() }
        guard hasFullAccess else { return show("افتح الإعدادات وشغّل Allow Full Access") }
        if sessionSeconds != nil { return beginViaApp() }
        guard AVAudioApplication.shared.recordPermission == .granted else { return show("افتح Ehki Trial الأول ووافق على الميكروفون") }
        let name = Store.get("live") ?? "none"
        busy = true
        tapped = Date()
        samples = 0
        firstAudio = 0
        if listenerName != name { Self.shared = makeListener(name).map { (name, $0) } }
        Probe.shared.start()
        Probe.shared.mark("live")
        let listener = listener
        begun = Task { try await listener?.begin() }
        early = []
        open = false
        Task { [weak self] in
            try? await self?.begun?.value
            self?.release()
        }
        capture.onAudio = { [weak self] chunk in
            guard let self else { return }
            if samples == 0 {
                firstAudio = Date().timeIntervalSince(tapped) * 1000
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
            samples += chunk.count
            if open { listener?.push(chunk) } else { early.append(chunk) }
        }
        capture.onEnded = { [weak self] reason in self?.captured(reason) }
        capture.start()
        speakButton.setTitle("خلصت", for: .normal)
        speakButton.backgroundColor = .systemRed
        startsButton.isHidden = true
        show("اتكلم حوالي 10 ثواني وبعدين دوس خلصت")
    }

    private func release() {
        guard !open else { return }
        open = true
        early.forEach { listener?.push($0) }
        early = []
    }

    private func finishSpeaking() {
        guard capture.capturing else { return }
        doneAt = Date()
        capture.stop()
    }

    private func captured(_ reason: String) {
        if reason != "stopped" { doneAt = Date() }
        speakButton.isEnabled = false
        show("لحظة...")
        Task {
            var text = ""
            do {
                try await begun?.value
                release()
                text = try await listener?.finish() ?? ""
            } catch {
                Journal.shared.add("live finish failed \(error)")
            }
            let wait = Date().timeIntervalSince(doneAt) * 1000
            if !text.isEmpty { textDocumentProxy.insertText(text + " ") }
            let result = Probe.shared.result()
            Probe.shared.stop()
            Journal.shared.add(String(format: "live place=%d listener=%@ reason=%@ firstAudio=%.0fms seconds=%.1f doneToText=%.0fms chars=%d peak=%.1f minFree=%.1f ", place + 1, listenerName, reason, firstAudio, Double(samples) / 16000, wait, text.count, result.peak, result.free) + result.heap)
            if reason != "stopped" { capture.rebuild() }
            busy = false
            speakButton.isEnabled = true
            render()
        }
    }

    @objc private func startsTapped() {
        guard !busy, hasFullAccess, AVAudioApplication.shared.recordPermission == .granted else { return }
        busy = true
        speakButton.isEnabled = false
        startsButton.isHidden = true
        Task {
            var times: [Double] = []
            for turn in 1...Self.startsPerPlace {
                show("بيجرّب يبدأ التسجيل \(turn) من \(Self.startsPerPlace)")
                if let time = await tryStart() {
                    times.append(time)
                } else {
                    Journal.shared.add("start \(turn) failed place=\(place + 1)")
                    capture.rebuild()
                    for _ in 0..<30 where !capture.ready { try? await Task.sleep(for: .milliseconds(100)) }
                }
                try? await Task.sleep(for: .milliseconds(300))
            }
            times.sort()
            Journal.shared.add(String(format: "starts place=%d ok=%d of %d medianMs=%.0f maxMs=%.0f ", place + 1, times.count, Self.startsPerPlace, times.isEmpty ? 0 : times[times.count / 2], times.last ?? 0) + Memory.read().line)
            Store.set("place", "\(place + 1)")
            busy = false
            speakButton.isEnabled = true
            render()
        }
    }

    private func tryStart() async -> Double? {
        await withCheckedContinuation { next in
            var answered = false
            let began = Date()
            @MainActor func answer(_ value: Double?) {
                guard !answered else { return }
                answered = true
                capture.onAudio = nil
                capture.onEnded = nil
                capture.stop()
                next.resume(returning: value)
            }
            capture.onAudio = { _ in answer(Date().timeIntervalSince(began) * 1000) }
            capture.onEnded = { _ in answer(nil) }
            guard capture.ready else { return answer(nil) }
            capture.start()
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { MainActor.assumeIsolated { answer(nil) } }
        }
    }

    private func beginViaApp() {
        viaApp = true
        busy = true
        tapped = Date()
        Store.remove("handoff")
        Signal.post(Signal.begin)
        speakButton.setTitle("خلصت", for: .normal)
        speakButton.backgroundColor = .systemRed
        show("التطبيق بيسمعك. اتكلم 10 ثواني وبعدين دوس خلصت")
    }

    private func finishViaApp() {
        doneAt = Date()
        speakButton.isEnabled = false
        show("لحظة...")
        Signal.post(Signal.end)
        let sent = doneAt
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            guard let self, viaApp, doneAt == sent else { return }
            Journal.shared.add("viaApp no answer in 10s")
            closeViaApp()
        }
    }

    private func receive() {
        guard viaApp, let text = Store.get("handoff") else { return }
        Store.remove("handoff")
        textDocumentProxy.insertText(text + " ")
        Journal.shared.add(String(format: "viaApp doneToText=%.0fms chars=%d session=%ds", Date().timeIntervalSince(doneAt) * 1000, text.count, sessionSeconds ?? -1))
        closeViaApp()
    }

    private func closeViaApp() {
        viaApp = false
        busy = false
        speakButton.isEnabled = true
        render()
    }

    private func show(_ text: String) {
        hint.text = text
    }

    private func render() {
        globe.isHidden = !needsInputModeSwitchKey
        guard !busy else { return }
        speakButton.backgroundColor = capture.ready ? .systemBlue : .systemGray
        speakButton.isEnabled = capture.ready
        if let seconds = sessionSeconds {
            startsButton.isHidden = true
            speakButton.setTitle("اتكلم عن طريق التطبيق", for: .normal)
            show(seconds < 300 ? String(format: "فاضل %d:%02d وبعدين دوس اتكلم", (300 - seconds) / 60, (300 - seconds) % 60) : "دوس اتكلم دلوقتي")
            return
        }
        speakButton.setTitle("اتكلم", for: .normal)
        startsButton.isHidden = place >= Self.places.count
        startsButton.setTitle("جرّب التسجيل \(Self.startsPerPlace) مرة", for: .normal)
        show(place < Self.places.count ? "\(place + 1) من 4 · \(Self.places[place])" : "خلصنا هنا. ارجع لـ Ehki Trial")
    }

    private func buildView() {
        let height = view.heightAnchor.constraint(equalToConstant: 210)
        height.priority = .defaultHigh
        height.isActive = true
        for button in [speakButton, startsButton] {
            button.titleLabel?.font = .preferredFont(forTextStyle: .headline)
            button.tintColor = .white
            button.backgroundColor = .systemIndigo
            button.layer.cornerRadius = 12
        }
        speakButton.accessibilityIdentifier = "speak"
        startsButton.accessibilityIdentifier = "starts"
        speakButton.addTarget(self, action: #selector(speakTapped), for: .touchUpInside)
        startsButton.addTarget(self, action: #selector(startsTapped), for: .touchUpInside)
        globe.setImage(UIImage(systemName: "globe"), for: .normal)
        globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        hint.font = .preferredFont(forTextStyle: .subheadline)
        hint.textAlignment = .center
        hint.numberOfLines = 2
        memory.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        memory.textColor = .secondaryLabel
        memory.textAlignment = .center
        for item in [speakButton, startsButton, globe, hint, memory] {
            item.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(item)
        }
        let edge = view.layoutMarginsGuide
        NSLayoutConstraint.activate([
            hint.topAnchor.constraint(equalTo: edge.topAnchor),
            hint.leadingAnchor.constraint(equalTo: edge.leadingAnchor),
            hint.trailingAnchor.constraint(equalTo: edge.trailingAnchor),
            speakButton.topAnchor.constraint(equalTo: hint.bottomAnchor, constant: 8),
            speakButton.leadingAnchor.constraint(equalTo: edge.leadingAnchor),
            speakButton.trailingAnchor.constraint(equalTo: edge.trailingAnchor),
            speakButton.heightAnchor.constraint(equalToConstant: 56),
            startsButton.topAnchor.constraint(equalTo: speakButton.bottomAnchor, constant: 8),
            startsButton.leadingAnchor.constraint(equalTo: edge.leadingAnchor),
            startsButton.trailingAnchor.constraint(equalTo: edge.trailingAnchor),
            startsButton.heightAnchor.constraint(equalToConstant: 44),
            globe.leadingAnchor.constraint(equalTo: edge.leadingAnchor),
            globe.bottomAnchor.constraint(equalTo: edge.bottomAnchor),
            globe.widthAnchor.constraint(equalToConstant: 44),
            globe.heightAnchor.constraint(equalToConstant: 36),
            memory.centerYAnchor.constraint(equalTo: globe.centerYAnchor),
            memory.centerXAnchor.constraint(equalTo: edge.centerXAnchor),
        ])
    }
}
