#if DEBUG
import AppKit
import CryptoKit
import EhkiCore
import EhkiMeetings
import EhkiTranslation
import SwiftUI

extension Demo {
    static func meeting(notes: Bool = true, stage: Meeting.Stage = .ready) -> Meeting {
        let start = Calendar.current.startOfDay(for: .now).addingTimeInterval(10 * 3600)
        var meeting = Meeting(title: "مراجعة الأسبوع", started: start, length: 1934, stage: stage)
        meeting.lines = [
            .init(id: 1, track: .others, start: 4, end: 9, text: "صباح الخير، نبدأ بالـ release بتاع الأسبوع ده؟"),
            .init(id: 2, track: .me, start: 10, end: 17, text: "أيوه. النسخة جاهزة، بس لسه فيه مشكلة في شاشة الدفع لما اللغة تبقى عربي."),
            .init(id: 3, track: .others, start: 19, end: 24, text: "يبقى ننزلها يوم الأربع بدل بكرة."),
            .init(id: 4, track: .me, start: 25, end: 27, text: "تمام، اتفقنا على الأربع."),
            .init(id: 5, track: .others, start: 41, end: 46, text: "I can test the payment screen before Wednesday."),
            .init(id: 6, track: .me, start: 52, end: 53, text: "ماشي", isUnsure: true),
            .init(id: 7, track: .me, start: 70, end: 76, text: "وأنا هبعت الـ screenshots لسارة النهارده."),
            .init(id: 8, track: .others, start: 80, end: 85, text: "هو مين اللي هيكلم العميل؟ لسه مش عارفين."),
        ]
        meeting.marks = [
            .init(.notWritten, track: .others, start: 31, end: 36), .init(.dictation, track: .me, start: 58, end: 66),
            .init(.pause, start: 90, end: 150),
        ]
        meeting.readyAt = stage == .ready ? start.addingTimeInterval(2400) : nil
        guard notes else { return meeting }
        meeting.notes = MeetingNotes(
            summary: [
                .init(text: "النسخة الجديدة هتنزل يوم الأربع بدل بكرة بسبب مشكلة في شاشة الدفع بالعربي.", points: [1]),
                .init(text: "الباقيين هيجربوا شاشة الدفع قبلها.", points: [2]),
            ],
            points: [
                .init(id: 1, kind: .decision, line: 3, words: "ننزلها يوم الأربع", text: "النسخة تنزل يوم الأربع.", agreed: 4, date: "يوم الأربع"),
                .init(id: 2, kind: .task, line: 5, words: "I can test the payment screen before Wednesday", text: "تجربة شاشة الدفع.", owner: "others", date: "before Wednesday"),
                .init(id: 3, kind: .task, line: 7, words: "هبعت الـ screenshots لسارة النهارده", text: "إرسال الـ screenshots لسارة.", owner: "me", date: "النهارده"),
                .init(id: 4, kind: .question, line: 8, words: "مين اللي هيكلم العميل", text: "مين هيكلم العميل؟"),
            ],
            dropped: 2, writer: "Gemma 4", written: start
        )
        meeting.notes?.points[2].isOwnerAccepted = true
        return meeting
    }

    static func withMeetings(
        _ items: [Meeting], ready: Bool = true, account: TranslatorID? = nil, connected: [TranslatorID] = [.chatGPT, .gemma], sound: (any CaptureSource)? = nil
    ) async -> AppModel {
        var place = place { MemoryLibrary() }
        place.translationWays = ways()
        place.meetingSound = sound ?? DemoCall()
        place.defaults.set(ready, forKey: "meetingsAreReady")
        place.defaults.set(account?.rawValue, forKey: "notesAccount")
        let folder = place.meetingsFolder
        let key = SymmetricKey(size: .bits256)
        place.openMeetings = { try MeetingStore(folder: folder, key: key) }
        if let store = try? MeetingStore(folder: folder, key: key) {
            for item in items {
                try? await store.save(item)
                if let recorder = try? MeetingRecorder(files: store.files(of: item.id), now: { 0 }) { _ = recorder.finish("demo") }
            }
        }
        fake(.cohere, in: place.folder)
        let model = AppModel(place: place)
        model.settings.finishedSetup = true
        model.navigation.go(to: .meetings)
        for id in connected {
            model.translation.account(id)?.connect()
            await model.translation.account(id)?.waitUntilDone()
            model.translation.account(id)?.isWelcoming = false
        }
        return model
    }

    static func shootMeetings(into folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            NSApp.appearance = NSAppearance(named: name)
            let look = "\(AppLanguage.code)-\(name == .aqua ? "light" : "dark")"
            for width in name == .aqua ? [800.0, 480.0] : [800.0] {
                let suffix = width > 500 ? look : "\(look)-narrow"
                func shoot(_ name: String, _ model: AppModel, height: Double = 820, sample: LiveMeeting? = nil, page: ((AppModel) -> AnyView)? = nil) async {
                    let view = PageFrame(model: model) { if let page { page(model) } else { MeetingsPage(model: model, sample: sample) } }
                    await save(view, width: width, height: height, to: folder.appending(path: "meetings-\(name)-\(suffix).png"), prepare: model)
                }
                let item = meeting()
                await shoot("setup", await withMeetings([], ready: false))
                await shoot("start", await withMeetings([item, meeting(notes: false, stage: .stuck)], account: .chatGPT))
                await shoot("live", await withMeetings([item]), sample: talking)
                await shoot("notes", await withMeetings([item], account: .gemma), height: 1100) { AnyView(MeetingPage(model: $0, meeting: item)) }
                await shoot("transcript", await withMeetings([item]), height: 1000) { AnyView(MeetingPage(model: $0, meeting: item, tab: .transcript, opened: 3)) }
                let plain = meeting(notes: false)
                await shoot("no-notes", await withMeetings([plain], account: .chatGPT)) { AnyView(MeetingPage(model: $0, meeting: plain, tab: .notes)) }
            }
            let model = await withMeetings([])
            var (paused, deaf) = (talking, talking)
            paused.isPaused = true
            (deaf.cannotHearOthers, deaf.others) = (true, -120)
            let pills = VStack(alignment: .trailing, spacing: 4) {
                MeetingPill(model: model, sample: talking)
                MeetingPill(model: model, sample: paused)
                MeetingPill(model: model, sample: deaf)
            }
            .padding(20).background(Color(white: 0.55))
            await save(pills, width: 500, height: 310, to: folder.appending(path: "meetings-pill-\(look).png"))
            await save(
                HStack(spacing: 20) {
                    Image(nsImage: MenuBarMark.picture(.waiting))
                    Image(nsImage: MeetingMark.added(to: MenuBarMark.picture(.waiting)))
                    Image(nsImage: MeetingMark.added(to: MenuBarMark.picture(.recording)))
                }
                .padding(), width: 200, height: 50, to: folder.appending(path: "meetings-menubar-\(look).png")
            )
        }
    }

    private static var talking: LiveMeeting {
        var live = LiveMeeting()
        (live.me, live.others, live.seconds) = (-34, -24, 754)
        return live
    }
}

final class DemoCall: CaptureSource, @unchecked Sendable {
    private struct Open: Capturing {
        let task: Task<Void, Never>
        func opening() -> Opening { .open(isAllowed: true) }
        func stop() async { task.cancel() }
    }

    func now() -> Double { ProcessInfo.processInfo.systemUptime }
    func usesHeadphones() -> Bool? { false }
    func playTestSound() async {}

    func open(microphone _: String?, _ sink: Sink) -> any Capturing {
        Open(task: Task.detached { [self] in
            while !Task.isCancelled {
                let time = now()
                for (track, pitch) in [(Track.me, 180.0), (.others, 240)] {
                    let samples = (0..<1600).map { Float(sin(Double($0) / 16_000 * pitch * 2 * .pi) * 0.05) }
                    sink.sound(track, Chunk(samples: samples, rate: 16_000, time: time - 0.1))
                }
                sink.tick(true)
                try? await Task.sleep(for: .milliseconds(100))
            }
        })
    }
}
#endif
