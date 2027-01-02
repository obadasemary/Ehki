import AppKit
import EhkiCore
import EhkiMeetings
import EhkiTranslation
import UniformTypeIdentifiers

extension Double {
    var clock: String {
        let seconds = Int(Swift.max(0, self))
        let (hours, minutes, rest) = (seconds / 3600, seconds / 60 % 60, seconds % 60)
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
    }
}

extension Track {
    var name: String { self == .me ? String(localized: "You") : String(localized: "The others") }
}

extension TranslatorID {
    var isOnThisMac: Bool { self == .gemma }
}

extension Meeting.Mark {
    var text: String {
        switch (kind, track) {
        case (.notWritten, _): String(localized: "Sound here was not written")
        case (.lost, .others): String(localized: "The others’ sound was lost here")
        case (.lost, _): String(localized: "Your microphone was lost here")
        case (.cannotHear, _): String(localized: "Nothing was heard from the others here")
        case (.dictation, _): String(localized: "You were dictating, so this was left out")
        case (.pause, _): String(localized: "Paused")
        }
    }
}

extension MeetingNotes.Point {
    static let shown: [(kind: Kind, title: String)] = [
        (.decision, String(localized: "Decisions")), (.task, String(localized: "Tasks")), (.question, String(localized: "Open questions")),
        (.discussed, String(localized: "Discussed, not clearly decided")), (.topic, String(localized: "Topics")),
    ]

    var ownerName: String? {
        switch owner {
        case "me": Track.me.name
        case "others": Track.others.name
        default: owner
        }
    }
}

enum MeetingText {
    enum Part: Identifiable {
        case line(Meeting.Line)
        case mark(Int, Meeting.Mark)

        var id: String {
            switch self {
            case let .line(line): "line \(line.id)"
            case let .mark(index, _): "mark \(index)"
            }
        }

        var start: Double {
            switch self {
            case let .line(line): line.start
            case let .mark(_, mark): mark.start
            }
        }
    }

    static func parts(of meeting: Meeting) -> [Part] {
        let all = meeting.lines.map(Part.line) + meeting.marks.enumerated().map { Part.mark($0.offset, $0.element) }
        return all.enumerated().sorted { ($0.element.start, $0.offset) < ($1.element.start, $1.offset) }.map(\.element)
    }

    static func message(days: Int, online name: String?) -> String {
        guard let name else {
            return String(localized: "I’d like to record this meeting on my Mac so an app can write my notes. The recording stays on my Mac and is deleted after \("\(days)") days. Does anyone mind?")
        }
        return String(localized: "I’d like to record this meeting on my Mac so an app can write my notes. The recording stays on my Mac and is deleted after \("\(days)") days. The text, not the sound, will be processed by \(name). Does anyone mind?")
    }

    static func markdown(_ meeting: Meeting) -> String {
        let date = meeting.started.formatted(Date.FormatStyle(date: .long, time: .shortened).locale(AppLanguage.locale))
        var text = "# \(meeting.title)\n\n\(date) · \(meeting.length.clock)\n"
        if meeting.wasInterrupted { text += "\n> \(String(localized: "The recording was cut short, and this is what was saved."))\n" }
        if let notes = meeting.notes { text += markdown(notes, in: meeting) }
        text += "\n## \(String(localized: "Transcript"))\n\n"
        for part in parts(of: meeting) {
            switch part {
            case let .line(line):
                let doubt = line.isUnsure ? " _(\(String(localized: "Not sure")))_" : ""
                text += "**\(line.track.name)** (\(line.start.clock)): \(line.text)\(doubt)\n\n"
            case let .mark(_, mark): text += "_\(mark.start.clock) · \(mark.text) · \((mark.end - mark.start).clock)_\n\n"
            }
        }
        return text
    }

    private static func markdown(_ notes: MeetingNotes, in meeting: Meeting) -> String {
        func time(_ line: Int) -> String { meeting.lines.first { $0.id == line }.map { " (\($0.start.clock))" } ?? "" }
        var text = ""
        if !notes.summary.isEmpty {
            text += "\n## \(String(localized: "Summary"))\n\n" + notes.summary.map(\.text).joined(separator: " ") + "\n"
        }
        for (kind, title) in MeetingNotes.Point.shown where !notes.points(kind).isEmpty {
            text += "\n## \(title)\n\n"
            for point in notes.points(kind) {
                let owner = point.ownerName.map { point.isOwnerAccepted ? " — \($0)" : " — \(String(localized: "Suggested: \($0)"))" } ?? ""
                text += "- \(kind == .task ? "[ ] " : "")\(point.text)\(owner)\(point.date.map { " · \($0)" } ?? "")\(time(point.line))\n"
            }
        }
        text += "\n_\(String(localized: "Written by \(notes.writer). It can be wrong, so check the lines behind it."))_\n"
        for span in notes.unread { text += "\n_\(span.start.clock)–\(span.end.clock) · \(String(localized: "Not read for the notes"))_\n" }
        return text
    }

    @MainActor
    static func export(_ meeting: Meeting) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = meeting.title.replacing(/[\/:]/, with: "-") + ".md"
        if let markdown = UTType(filenameExtension: "md") { panel.allowedContentTypes = [markdown] }
        panel.begin { answer in
            guard answer == .OK, let url = panel.url else { return }
            do { try Data(markdown(meeting).utf8).write(to: url, options: .atomic) } catch { NSAlert(error: error).runModal() }
        }
    }
}
