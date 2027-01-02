import AVFoundation
import Speech
import SwiftUI
import UIKit

@main
struct TrialApp: App {
    var body: some Scene {
        WindowGroup { Screen().environment(\.layoutDirection, .rightToLeft) }
    }
}

final class TrialField: UITextView {
    override var textInputMode: UITextInputMode? {
        UITextInputMode.activeInputModes.first { $0.primaryLanguage == "arz" } ?? super.textInputMode
    }
}

struct Field: UIViewRepresentable {
    let model: Trial

    func makeUIView(context: Context) -> TrialField {
        let field = TrialField()
        field.font = .preferredFont(forTextStyle: .body)
        field.backgroundColor = .secondarySystemBackground
        field.layer.cornerRadius = 10
        field.accessibilityIdentifier = "field"
        model.field = field
        return field
    }

    func updateUIView(_ view: TrialField, context: Context) {}
}

@MainActor
final class Trial: ObservableObject {
    @Published var report = ""
    @Published var microphone = AVAudioApplication.shared.recordPermission == .granted
    @Published var apple = ""
    @Published var status = ""
    @Published var running = false
    weak var field: TrialField?
    private var started = false

    func launch() async {
        guard !started else { return }
        started = true
        let arguments = ProcessInfo.processInfo.arguments
        var system = utsname()
        uname(&system)
        let machine = withUnsafePointer(to: &system.machine) { $0.withMemoryRebound(to: CChar.self, capacity: 256) { String(cString: $0) } }
        Journal.shared.add("app open \(machine) \(UIDevice.current.systemVersion) keyboardOn=\(keyboardOn) microphone=\(microphone) " + Memory.read().line)
        if let index = arguments.firstIndex(of: "--live"), index + 1 < arguments.count { Store.set("live", arguments[index + 1]) }
        if arguments.contains("--again") { Store.set("place", "0") }
        await checkApple()
        if arguments.contains("--app-clips") {
            for name in ["apple", "tinySlim", "tiny"] { await appClips(name) }
        }
        if arguments.contains("--clips") { await clips() }
        refresh()
        Journal.shared.add("launch done")
    }

    var keyboardOn: Bool { UITextInputMode.activeInputModes.contains { $0.primaryLanguage == "arz" } }

    func checkApple() async {
        let text = await AppleArabic.describe()
        Journal.shared.add(text)
        apple = text
    }

    func refresh() {
        report = Journal.report()
        try? report.write(to: URL.documentsDirectory.appending(path: "report.txt"), atomically: true, encoding: .utf8)
    }

    func allow() async {
        microphone = await AVAudioApplication.requestRecordPermission()
        Journal.shared.add("microphone=\(microphone)")
    }

    func download() async {
        status = "بيحمّل عربي Apple..."
        do {
            for choice in await AppleArabic.modules() {
                if let request = try await AssetInventory.assetInstallationRequest(supporting: [choice.module]) { try await request.downloadAndInstall() }
            }
            status = "عربي Apple جاهز"
        } catch {
            status = "التحميل ما كملش"
            Journal.shared.add("apple download failed \(error)")
        }
        await checkApple()
    }

    private func appClips(_ name: String) async {
        guard let listener = makeListener(name) else { return }
        Probe.shared.start()
        for seconds in [10, 10, 10, 60] {
            Probe.shared.mark("appclip")
            do {
                let began = Date()
                try await listener.begin()
                let ready = Date()
                guard let clip = Clip("long", seconds: seconds) else { throw Failure(description: "no clip") }
                while let samples = clip.read(1600) { listener.push(samples) }
                let text = try await listener.finish()
                let result = Probe.shared.result()
                Journal.shared.add(String(format: "appclip %@ %ds begin=%.0fms all=%.0fms chars=%d peak=%.1f", name, seconds, ready.timeIntervalSince(began) * 1000, Date().timeIntervalSince(ready) * 1000, text.count, result.peak))
            } catch {
                Journal.shared.add("appclip \(name) failed \(error)")
                break
            }
        }
        await listener.unload()
        Probe.shared.stop()
    }

    func clips() async {
        guard !running else { return }
        guard keyboardOn else {
            status = "شغّل الكيبورد الأول"
            return
        }
        running = true
        UIApplication.shared.isIdleTimerDisabled = true
        defer {
            running = false
            UIApplication.shared.isIdleTimerDisabled = false
            field?.resignFirstResponder()
            refresh()
        }
        var live = "none"
        var names = ["apple", "tinySlim", "tiny"]
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "--clips"), index + 1 < arguments.count { names = arguments[index + 1].split(separator: ",").map(String.init) }
        if await AppleArabic.installed() == nil { names.removeAll { $0 == "apple" } }
        Journal.shared.add(await AppleArabic.describe())
        for name in names {
            status = "بيختبر \(name)، سيب الشاشة مفتوحة"
            let outcome = await keyboardRun(name)
            Journal.shared.add("keyboard run \(name) outcome=\(outcome)")
            if outcome == "passed" { live = name }
            if outcome == "no keyboard" {
                status = "الكيبورد ما ظهرش. اختار Ehki Trial من الكرة الأرضية وجرّب تاني"
                return
            }
        }
        Store.set("live", live)
        Journal.shared.add("live listener=\(live)")
        status = "خلص. الاختيار: \(live)"
    }

    private func keyboardRun(_ name: String) async -> String {
        let id = UUID().uuidString.prefix(6)
        Store.remove("result")
        Store.remove("pulse")
        Store.set("command", "\(id) \(name)")
        field?.resignFirstResponder()
        try? await Task.sleep(for: .seconds(1))
        field?.becomeFirstResponder()
        var waited = 0
        var silent = 0
        while true {
            try? await Task.sleep(for: .seconds(1))
            waited += 1
            if let result = Store.get("result"), result.hasPrefix(id) { return String(result.split(separator: " ")[1]) }
            if Store.get("command")?.isEmpty == false {
                if waited > 20 {
                    Store.set("command", "")
                    return "no keyboard"
                }
                continue
            }
            let pulse = Double(Store.get("pulse") ?? "") ?? 0
            silent = Date().timeIntervalSince1970 - pulse > 5 ? silent + 1 : 0
            if silent > 5 { return "closed" }
            if waited > 400 { return "too long" }
        }
    }
}

struct Screen: View {
    @StateObject private var trial = Trial()
    @StateObject private var session = Session()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Ehki Trial").font(.title.bold())
                step("1. وافق على الميكروفون", done: trial.microphone) { Task { await trial.allow() } }
                step("2. شغّل الكيبورد", done: trial.keyboardOn) {
                    UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
                }
                if trial.apple.contains("status=supported") {
                    step("3. حمّل عربي Apple", done: false) { Task { await trial.download() } }
                }
                step("4. ابدأ اختبار الذاكرة", done: false) { Task { await trial.clips() } }
                step(session.running ? "وقف الميكروفون" : "5. ابدأ جلسة الـ 5 دقايق", done: false) {
                    session.running ? session.stop() : session.start()
                }
                .tint(session.running ? .red : .blue)
                Text(trial.status).font(.headline)
                Field(model: trial).frame(height: 70)
                step("6. انسخ التقرير", done: false) {
                    trial.refresh()
                    UIPasteboard.general.string = trial.report
                    trial.status = "اتنسخ"
                }
                Text(trial.report).font(.system(size: 10, design: .monospaced)).environment(\.layoutDirection, .leftToRight)
                Button("امسح كل الأرقام", role: .destructive) {
                    Store.clear()
                    trial.refresh()
                }
            }
            .padding()
        }
        .scrollDismissesKeyboard(.never)
        .task { await trial.launch() }
        .onChange(of: phase) { _, now in
            if now == .active { trial.objectWillChange.send() }
            trial.refresh()
        }
    }

    private func step(_ title: String, done: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                if done { Image(systemName: "checkmark.circle.fill") }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }
}
