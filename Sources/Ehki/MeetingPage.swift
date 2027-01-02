import EhkiCore
import EhkiMeetings
import EhkiTranslation
import SwiftUI

struct MeetingPage: View {
    enum Tab: Hashable { case notes, transcript }

    let model: AppModel
    let meeting: Meeting
    @State private var tab: Tab
    @State private var opened: Int?
    @State private var title: String
    @State private var isDeleting = false
    @State private var isDeletingAudio = false
    @State private var hasCopied = false
    @State private var player = MeetingPlayer()
    @FocusState private var isNaming: Bool

    init(model: AppModel, meeting: Meeting, tab: Tab? = nil, opened: Int? = nil) {
        self.model = model
        self.meeting = meeting
        _tab = State(initialValue: tab ?? (meeting.notes == nil ? .transcript : .notes))
        _opened = State(initialValue: opened)
        _title = State(initialValue: meeting.title)
    }

    private var meetings: Meetings { model.meetings }

    var body: some View {
        ScrollViewReader { scroll in
            PageScroll {
                header
                MeetingProblem(model: model)
                if meeting.wasInterrupted { Notice(Text("The recording was cut short, and this is what was saved.")) }
                stage
                if meeting.stage == .ready || meeting.hasWords {
                    Segments(title: "Show", selection: $tab, choices: [(.notes, Text("Notes")), (.transcript, Text("Transcript"))]).fixedSize()
                    if tab == .notes { MeetingNotesView(model: model, meeting: meeting, open: open) } else { transcript }
                }
            }
            .onChange(of: meeting.title) { _, new in if !isNaming { title = new } }
            .onChange(of: opened, initial: true) { _, line in
                guard let line else { return }
                DispatchQueue.main.async { scroll.scrollTo("line \(line)", anchor: .center) }
            }
        }
        .onDisappear {
            player.stop()
            meetings.rename(meeting.id, to: title)
        }
    }

    private func open(_ line: Int) {
        tab = .transcript
        opened = line
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { model.navigation.meeting = nil } label: {
                Label("Meetings", systemImage: "chevron.backward").font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.link)
            }
            .buttonStyle(.plain)
            TextField("Name of the meeting", text: $title)
                .textFieldStyle(.plain).font(.system(size: 22, weight: .bold)).focused($isNaming)
                .onSubmit { isNaming = false }
                .onChange(of: isNaming) { _, isNaming in
                    guard !isNaming else { return }
                    meetings.rename(meeting.id, to: title)
                    if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { title = meeting.title }
                }
            details.font(.system(size: 12)).foregroundStyle(Palette.dim).monospacedDigit()
            actions
        }
        .padding(.top, 8)
        .confirmationDialog("Delete this meeting?", isPresented: $isDeleting) {
            Button("Delete", role: .destructive) {
                model.navigation.meeting = nil
                meetings.delete(meeting.id)
            }
        } message: {
            if model.iCloud?.sharesMeetings == true {
                let rest = Text("Its transcript and notes are deleted from this Mac, your iCloud and your other devices, with its sound. They cannot be brought back.")
                if let writer = meeting.notes?.writer, writer != TranslatorID.gemma.name {
                    rest + Text(verbatim: " ") + Text("The text already sent to \(writer) follows its own rules.")
                } else {
                    rest
                }
            } else if let writer = meeting.notes?.writer, writer != TranslatorID.gemma.name {
                Text("Its sound, transcript and notes are deleted from this Mac and cannot be brought back. The text already sent to \(writer) follows its own rules.")
            } else {
                Text("Its sound, transcript and notes are deleted from this Mac and cannot be brought back.")
            }
        }
        .confirmationDialog("Delete only the sound?", isPresented: $isDeletingAudio) {
            Button("Delete the sound", role: .destructive) {
                player.stop()
                meetings.deleteAudio(of: meeting.id)
            }
        } message: {
            Text("The transcript and the notes stay. You cannot play the lines or write the transcript again.")
        }
    }

    private var details: Text {
        let when = Text(meeting.started, format: .dateTime.weekday(.wide).day().month(.wide).hour().minute()) + Text(verbatim: " · \(meeting.length.clock)")
        guard meeting.isAudioKept else { return when + Text(verbatim: " · ") + Text(meeting.isSoundElsewhere == true ? "Its sound is not on this Mac" : "Sound deleted") }
        guard let end = meetings.audioEnds(for: meeting) else { return when }
        return when + Text(verbatim: " · ") + Text("Sound is deleted on \(end.formatted(.dateTime.day().month(.wide).locale(AppLanguage.locale)))")
    }

    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                keeping
                deleting
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) { keeping }
                HStack(spacing: 8) { deleting }
            }
        }
    }

    @ViewBuilder
    private var keeping: some View {
        if meeting.hasWords {
            Button(hasCopied ? "Copied" : "Copy all") {
                model.copy(MeetingText.markdown(meeting))
                hasCopied = true
            }
            .buttonStyle(.ehkiSmall)
            Button("Export…") { MeetingText.export(meeting) }.buttonStyle(.ehkiSmall)
        }
    }

    @ViewBuilder
    private var deleting: some View {
        if meeting.isAudioKept, [.ready, .stuck].contains(meeting.stage) {
            Button("Delete the sound…") { isDeletingAudio = true }.buttonStyle(.ehkiSmall)
        }
        Button("Delete…") { isDeleting = true }.buttonStyle(.ehkiDanger)
    }

    @ViewBuilder
    private var stage: some View {
        switch meeting.stage {
        case .recording, .ready: EmptyView()
        case .stuck:
            Notice(text: meeting.isAudioKept ? Text("The transcript is not finished. The sound is still here.") : Text("The transcript is not finished, and its sound was deleted.")) {
                if meeting.isAudioKept { Button("Try again") { meetings.writeAgain(meeting.id) } }
            }
        case .writing:
            VStack(alignment: .leading, spacing: 8) {
                if !meetings.isListenerReady {
                    Text("The transcript is written after you download Cohere 2B.")
                    Button("Download…") {
                        model.navigation.go(to: .settings)
                        model.navigation.wantsListeners = true
                    }
                    .buttonStyle(.ehkiSmall)
                } else if meetings.isRecording {
                    Text("The transcript is written after the meeting that is being recorded.")
                } else {
                    Text("Writing the transcript…")
                    ProgressView(value: meetings.writing?.id == meeting.id ? meetings.writing?.part : 0).tint(Palette.accent)
                    Text("You can close the window or quit. It continues next time.").font(.system(size: 12)).foregroundStyle(Palette.dim)
                }
            }
            .card()
        }
    }

    @ViewBuilder
    private var transcript: some View {
        let parts = MeetingText.parts(of: meeting)
        if parts.isEmpty {
            EmptyMessage(symbol: "text.bubble", title: Text("No speech heard"))
        } else {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(parts) { part in
                    Group {
                        switch part {
                        case let .line(line): row(line)
                        case let .mark(_, mark): row(mark)
                        }
                    }
                    .id(part.id)
                }
            }
            .card(padding: 6)
        }
    }

    private func row(_ line: Meeting.Line) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: line.start.clock).font(.system(size: 12)).monospacedDigit().foregroundStyle(Palette.dim).frame(width: 52, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Circle().fill(line.track == .me ? Palette.arabic : Palette.english).frame(width: 7, height: 7).accessibilityHidden(true)
                    Text(verbatim: line.track.name).font(.system(size: 12, weight: .semibold))
                    if line.isUnsure {
                        Text("Not sure").font(.system(size: 11)).foregroundStyle(Palette.warning).padding(.horizontal, 6).padding(.vertical, 1)
                            .background(Palette.warningWash, in: .capsule).help("This may not be speech, or the words may be wrong.")
                    }
                }
                Spoken(line.text).font(.system(size: 14.5)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let sound = meetings.sound(of: line, in: meeting.id) {
                let isPlaying = player.playing == line.id
                Button(isPlaying ? "Stop" : "Play", systemImage: isPlaying ? "stop.fill" : "play.fill") { player.toggle(line, from: sound) }
                    .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Palette.dim).frame(width: 24, height: 24)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(opened == line.id ? Palette.wash : .clear, in: .rect(cornerRadius: 8))
    }

    private func row(_ mark: Meeting.Mark) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: mark.start.clock).monospacedDigit().frame(width: 52, alignment: .leading)
            (Text(verbatim: mark.text) + Text(verbatim: " · \((mark.end - mark.start).clock)")).italic()
        }
        .font(.system(size: 12)).foregroundStyle(Palette.dim)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
    }
}

private struct MeetingNotesView: View {
    let model: AppModel
    let meeting: Meeting
    let open: (Int) -> Void

    private var meetings: Meetings { model.meetings }

    var body: some View {
        if let problem = meetings.notesProblems[meeting.id] { Notice(text: Text("The notes were not written. The transcript is complete.")) { retry(problem) } }
        if let part = meetings.writingNotes[meeting.id] {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(meetings.notesAccount?.id.name ?? "") is writing the notes…")
                ProgressView(value: part).tint(Palette.accent)
            }
            .card()
        } else if let notes = meeting.notes {
            written(notes)
        } else if meeting.stage == .ready {
            if meeting.hasWords { offer } else { EmptyMessage(symbol: "text.bubble", title: Text("No speech heard")) }
        }
    }

    @ViewBuilder
    private func retry(_ problem: TranslationProblem) -> some View {
        if problem == .signedOut {
            Button("Connect…") {
                model.navigation.go(to: .settings)
                model.navigation.wantsTranslation = true
            }
        } else if meetings.notesAccount != nil {
            Button("Try again") { meetings.writeNotes(of: meeting.id) }
        }
    }

    @ViewBuilder
    private var offer: some View {
        if let account = meetings.notesAccount {
            VStack(alignment: .leading, spacing: 10) {
                Text("This meeting has no notes yet.")
                Text(account.id.isOnThisMac ? model.notesStayHere : "The text of this transcript goes to \(account.id.name) through your account. The sound never does.")
                    .font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
                Button("Write notes with \(account.id.name)") { meetings.writeNotes(of: meeting.id) }.buttonStyle(.ehkiMain)
            }
            .card()
        } else {
            Text("The transcript is complete by itself. Choose who writes notes if you want them.").font(.system(size: 13)).foregroundStyle(Palette.dim)
        }
        NotesAccountSetting(model: model)
    }

    @ViewBuilder
    private func written(_ notes: MeetingNotes) -> some View {
        if !notes.summary.isEmpty {
            SectionTitle("Summary")
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(notes.summary.enumerated()), id: \.offset) { _, sentence in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Spoken(sentence.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                        if let point = notes.points.first(where: { sentence.points.contains($0.id) }) { source(point.line) }
                    }
                }
            }
            .card()
        }
        ForEach(MeetingNotes.Point.shown, id: \.kind) { kind, title in
            let points = notes.points(kind)
            if !points.isEmpty {
                SectionTitle(Text(verbatim: title))
                Rows { ForEach(points) { row($0) } }
            }
        }
        if notes.points.isEmpty { EmptyMessage(symbol: "list.bullet", title: Text("Nothing certain was found"), detail: Text("The transcript is complete.")) }
        VStack(alignment: .leading, spacing: 3) {
            Text("Written by \(notes.writer). It can be wrong, so check the lines behind it.")
            if notes.dropped > 0 { Text("Points left out because their words are not in the transcript: \("\(notes.dropped)")") }
            ForEach(Array(notes.unread.enumerated()), id: \.offset) { _, span in
                (Text("Not read for the notes") + Text(verbatim: " · \(span.start.clock)–\(span.end.clock)")).foregroundStyle(Palette.warning)
            }
        }
        .font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 2)
        if let account = meetings.notesAccount, meeting.stage == .ready {
            Button("Write again with \(account.id.name)") { meetings.writeNotes(of: meeting.id) }.buttonStyle(.ehkiSmall)
        }
    }

    private func row(_ point: MeetingNotes.Point) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Spoken(point.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                if point.ownerName != nil || point.date != nil {
                    HStack(spacing: 8) {
                        if let owner = point.ownerName {
                            if point.isOwnerAccepted {
                                Spoken(owner).fontWeight(.medium)
                            } else {
                                Text("Suggested: \(owner)").foregroundStyle(Palette.dim)
                                Button("Accept") { meetings.acceptOwner(of: point.id, in: meeting.id) }.buttonStyle(.ehkiSmall)
                            }
                        }
                        if let date = point.date { Label { Spoken(date) } icon: { Image(systemName: "calendar") }.foregroundStyle(Palette.dim) }
                    }
                    .font(.system(size: 12.5))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            source(point.line)
        }
    }

    @ViewBuilder
    private func source(_ id: Int) -> some View {
        if let line = meeting.lines.first(where: { $0.id == id }) {
            Button { open(id) } label: {
                Text(verbatim: line.start.clock).font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(Palette.link)
            }
            .buttonStyle(.plain)
            .help(Text(verbatim: line.text))
            .accessibilityLabel("Open the line at \(line.start.clock)")
        }
    }
}

extension AppModel {
    var notesStayHere: LocalizedStringKey {
        iCloud?.sharesMeetings == true ? "The notes are written on this Mac. Their only copy elsewhere is the one in your iCloud." : "Nothing leaves this Mac."
    }
}
