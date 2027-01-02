import EhkiCore
import EhkiMeetings
import EhkiTranslation
import SwiftUI

struct MeetingsPage: View {
    let model: AppModel
    var sample: LiveMeeting?

    var body: some View {
        if let id = model.navigation.meeting, let meeting = model.meetings.meeting(id) {
            MeetingPage(model: model, meeting: meeting).id(id)
        } else {
            PageView(title: "Meetings") { content }
        }
    }

    private struct Day: Identifiable {
        let id: Date
        var meetings: [Meeting]
    }

    @ViewBuilder
    private var content: some View {
        let meetings = model.meetings!
        Notice(Text("This is a trial. It can miss short replies or write a word nobody said, and it is weakest when Arabic and English are mixed. Check what matters."))
        MeetingProblem(model: model)
        if meetings.isRecording || sample != nil {
            LiveCard(model: model, live: sample ?? meetings.live)
        } else if meetings.setup == .ready {
            StartCard(model: model)
        } else {
            SetupCard(model: model)
        }
        if !model.isInstalled(.cohere) {
            Notice(text: Text("Cohere 2B writes the transcript, and it is not on this Mac yet. You can record now, and it is written after the download.")) {
                Button("Download…") {
                    model.navigation.go(to: .settings)
                    model.navigation.wantsListeners = true
                }
            }
        }
        SectionTitle("Notes")
        NotesAccountSetting(model: model)
        ForEach(days) { day in
            SectionTitle(title(of: day.id))
            Rows { ForEach(day.meetings) { row($0) } }
        }
        if days.isEmpty, meetings.hasLoaded, meetings.problem == nil {
            EmptyMessage(symbol: "person.2.wave.2", title: Text("Your meetings will be here"), detail: Text("Ehki never starts one by itself."))
        }
    }

    private func row(_ meeting: Meeting) -> some View {
        Button { model.navigation.meeting = meeting.id } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Spoken(meeting.title).font(.system(size: 14.5, weight: .medium))
                    (Text(meeting.started, format: .dateTime.hour().minute()) + Text(verbatim: " · \(meeting.length.clock)"))
                        .font(.system(size: 12)).foregroundStyle(Palette.dim).monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                MeetingStageLabel(model: model, meeting: meeting)
                Image(systemName: "chevron.forward").font(.system(size: 11)).foregroundStyle(Palette.dim).accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var days: [Day] {
        model.meetings.all.filter { $0.stage != .recording }.sorted { $0.started > $1.started }.reduce(into: []) { days, meeting in
            let day = Calendar.current.startOfDay(for: meeting.started)
            if days.last?.id == day { days[days.count - 1].meetings.append(meeting) } else { days.append(Day(id: day, meetings: [meeting])) }
        }
    }

    private func title(of day: Date) -> Text {
        if Calendar.current.isDateInToday(day) { return Text("Today") }
        if Calendar.current.isDateInYesterday(day) { return Text("Yesterday") }
        return Text(day, format: .dateTime.weekday(.wide).day().month(.wide).year())
    }
}

struct MeetingStageLabel: View {
    let model: AppModel
    let meeting: Meeting

    var body: some View {
        Group {
            switch meeting.stage {
            case .recording: Text("Recording")
            case .writing:
                if let writing = model.meetings.writing, writing.id == meeting.id {
                    Text("Writing \(writing.part.formatted(.percent.precision(.fractionLength(0))))")
                } else {
                    Text("Waiting to be written")
                }
            case .stuck: Text("Not finished").foregroundStyle(Palette.danger)
            case .ready:
                if model.meetings.writingNotes[meeting.id] != nil { Text("Writing notes…") } else if meeting.notes != nil { Text("With notes") }
            }
        }
        .font(.system(size: 12)).foregroundStyle(Palette.dim).monospacedDigit()
    }
}

struct MeetingProblem: View {
    let model: AppModel
    @State private var isStartingOver = false

    var body: some View {
        switch model.meetings.problem {
        case .cannotOpen:
            Notice(text: Text("Your meetings cannot be opened.")) { Button("Try again") { Task { await model.meetings.open() } } }
        case .madeByNewerVersion: Notice(Text("Your meetings were made by a newer version of Ehki. Update Ehki to open them."))
        case .cannotSave: Notice(Text("The last change to a meeting could not be saved."))
        case .diskFull: Notice(Text("The disk is almost full, so the recording stopped. What was recorded is saved."))
        case .cannotStart:
            Notice(text: Text("The meeting did not start. Ehki needs the microphone.")) {
                Button("Open System Settings") { model.place.openPrivacy("Privacy_Microphone") }
            }
        case .lostKey:
            Notice(text: Text("The key that opens your meetings is missing or changed.")) {
                Button("Start a new list…") { isStartingOver = true }
                    .confirmationDialog("Start a new list of meetings?", isPresented: $isStartingOver) {
                        Button("Start a new list") { model.meetings.startOver() }
                    } message: {
                        Text("The old one is moved aside on this Mac, not deleted. It cannot be read without its key.")
                    }
            }
        case nil:
            if model.meetings.unreadable > 0 { Notice(Text("Meetings that could not be read: \("\(model.meetings.unreadable)")")) }
        }
    }
}

private struct SetupCard: View {
    let model: AppModel

    var body: some View {
        let meetings = model.meetings!
        if let problem = meetings.setupProblem { notice(problem) }
        VStack(alignment: .leading, spacing: 10) {
            Text("Before your first meeting").font(.system(size: 15, weight: .semibold))
            point("waveform", "Ehki records your microphone and the sound of this Mac, which is the others. Anything the Mac plays is recorded too, like music and alerts.")
            point("lock", "The sound stays on this Mac, encrypted, and is deleted \("\(meetings.audioDays)") days after the transcript is ready.")
            point("hand.raised", "Recording people may need their agreement. Tell them first.")
            HStack(spacing: 12) {
                Button("Allow and test") { meetings.tryRecording() }.buttonStyle(.ehkiMain).disabled(meetings.setup == .trying)
                if meetings.setup == .trying {
                    ProgressView().controlSize(.small)
                    Text("Answer macOS if it asks. Then you hear a short sound.").font(.system(size: 12)).foregroundStyle(Palette.dim)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("macOS asks once. Then Ehki plays a short sound to check that it hears it.").font(.system(size: 12)).foregroundStyle(Palette.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 4)
        }
        .card()
    }

    private func point(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).frame(width: 18).foregroundStyle(Palette.accent).accessibilityHidden(true)
            Text(text).font(.system(size: 13.5)).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func notice(_ problem: Meetings.SetupProblem) -> some View {
        switch problem {
        case .microphoneNotAllowed:
            Notice(text: Text("Ehki is not allowed to use the microphone.")) {
                Button("Open System Settings") { model.place.openPrivacy("Privacy_Microphone") }
            }
        case .microphoneSilent: Notice(Text("Your microphone gave no sound. Choose another one in Settings, then test again."))
        case .othersNotAllowed:
            Notice(text: Text("Ehki is not allowed to hear the sound of this Mac. Allow it under System Audio Recording, then test again.")) {
                Button("Open System Settings") { model.place.openPrivacy("Privacy_AudioCapture") }
            }
        case .othersNotHeard: Notice(Text("Ehki did not hear its test sound. Turn the volume up a little, then test again."))
        case .unanswered:
            Notice(text: Text("macOS did not answer, and sound in Ehki can stay broken until it opens again.")) {
                Button("Reopen Ehki") { model.place.reopen() }
            }
        }
    }
}

private struct StartCard: View {
    let model: AppModel
    @State private var title = ""
    @State private var hasCopied = false
    @State private var usesHeadphones: Bool?
    @FocusState private var isTyping: Bool

    var body: some View {
        let meetings = model.meetings!
        let online = meetings.notesAccount.flatMap { $0.id.isOnThisMac ? nil : $0.id.name }
        let message = MeetingText.message(days: meetings.audioDays, online: online)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                TextField("Name of the meeting", text: $title).textFieldStyle(.plain).focused($isTyping).onSubmit { meetings.record(title: title) }
                    .padding(.horizontal, 11).frame(minHeight: 34).field(isFocused: isTyping)
                Button("Start recording") { meetings.record(title: title) }.buttonStyle(.ehkiMain).disabled(!meetings.canRecord)
            }
            HStack(spacing: 8) {
                Image(systemName: "mic").foregroundStyle(Palette.dim).accessibilityHidden(true)
                Spoken(microphone).font(.system(size: 13))
                if usesHeadphones == true { Text("With headphones").font(.system(size: 13)).foregroundStyle(Palette.dim) }
            }
            if usesHeadphones == false {
                Label { Text("Headphones work best. On speakers, Ehki tries to take the others’ voices out of your sound after the call. Some of their words can still be written as yours, and a few of yours can be lost.").fixedSize(horizontal: false, vertical: true) } icon: {
                    Image(systemName: "headphones")
                }
                .font(.system(size: 13)).foregroundStyle(Palette.warning)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Tell the others first").font(.system(size: 12)).foregroundStyle(Palette.dim)
                Text(verbatim: message).font(.system(size: 13.5)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                Button(hasCopied ? "Copied" : "Copy") {
                    model.copy(message)
                    hasCopied = true
                }
                .buttonStyle(.ehkiSmall)
            }
            .padding(12)
            .inset()
        }
        .card()
        .task {
            while !Task.isCancelled {
                usesHeadphones = meetings.usesHeadphones
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private var microphone: String {
        let chosen = model.settings.microphone.flatMap { id in model.place.microphones().first { $0.id == id } }
        return (chosen ?? model.place.defaultMicrophone())?.name ?? String(localized: "No microphone")
    }
}

struct LiveCard: View {
    let model: AppModel
    let live: LiveMeeting

    var body: some View {
        let meetings = model.meetings!
        if meetings.isOtherSideRefused {
            Notice(text: Text("macOS does not let Ehki hear the others. Only your microphone is recorded.")) {
                Button("Open System Settings") { model.place.openPrivacy("Privacy_AudioCapture") }
            }
        } else if live.cannotHearOthers, !live.isPaused {
            Notice(Text("Cannot hear the others. If they are talking now, pause and resume."))
        }
        if live.isMicrophoneSilent, !live.isPaused { Notice(Text("Your microphone is silent. Check that it is on.")) }
        if meetings.pausedBySleep { Notice(Text("The Mac slept, so the meeting is paused. Resume if it is still going.")) }
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Spoken(meetings.current?.title ?? String(localized: "Meeting")).font(.system(size: 15, weight: .semibold))
                    RecordingTime(live: live)
                }
                Spacer(minLength: 0)
                MeetingButtons(model: model, live: live)
            }
            TrackLevels(live: live)
            Text("Muting yourself in the call does not mute Ehki. Use Pause. What you dictate now is left out.")
                .font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }
}

struct NotesAccountSetting: View {
    let model: AppModel

    var body: some View {
        let meetings = model.meetings!
        let choices = model.translation.ready.filter { $0.service is any AnsweringService }
        Rows {
            if choices.isEmpty {
                Setting(title: "Write notes with", detail: "Connect an account, or download Gemma for this Mac. Without one you still get the full transcript.") {
                    Button("Connect…") {
                        model.navigation.go(to: .settings)
                        model.navigation.wantsTranslation = true
                    }
                    .buttonStyle(.ehkiSmall)
                }
            } else {
                Setting(title: "Write notes with", detail: "Summary, decisions, tasks and open questions. Without it you still get the full transcript.") {
                    Picker("Write notes with", selection: Binding(get: { meetings.notesAccount?.id }, set: { meetings.notesWriter = $0 })) {
                        Text("Nobody").tag(TranslatorID?.none)
                        ForEach(choices) { Text(verbatim: $0.id.name).tag(TranslatorID?.some($0.id)) }
                    }
                }
                if let id = meetings.notesAccount?.id { NotesPrivacy(model: model, id: id) }
            }
        }
    }
}

struct NotesPrivacy: View {
    let model: AppModel
    let id: TranslatorID

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(id.isOnThisMac ? model.notesStayHere : "After each new meeting, the text of its transcript goes to \(id.name) through your account. The sound never does.")
                .foregroundStyle(Palette.dim)
            if [.antigravity, .geminiKey].contains(id) {
                Text("On a free Google account or key, Google may use the text and people may read it. Do not use it for a work meeting.").foregroundStyle(Palette.warning)
            }
        }
        .font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
    }
}
