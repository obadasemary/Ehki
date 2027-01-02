import EhkiLibrary
import Foundation

enum NotesCheck {
    struct Draft: Decodable {
        let kind: String
        let line: Int
        let words: String
        let agreed: Int?
        let owner: String?
        let date: String?
        let text: String?

        private enum CodingKeys: CodingKey { case kind, line, words, agreed, owner, date, text }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            kind = try values.decode(String.self, forKey: .kind)
            line = try values.decode(Int.self, forKey: .line)
            words = try values.decode(String.self, forKey: .words)
            agreed = try? values.decode(Int.self, forKey: .agreed)
            owner = try? values.decode(String.self, forKey: .owner)
            date = try? values.decode(String.self, forKey: .date)
            text = try? values.decode(String.self, forKey: .text)
        }
    }

    private struct Lenient<Value: Decodable>: Decodable {
        let value: Value?
        init(from decoder: any Decoder) throws { value = try? Value(from: decoder) }
    }

    private struct Points: Decodable { let points: [Lenient<Draft>] }

    private struct Sentences: Decodable {
        struct Sentence: Decodable {
            let text: String
            let points: [Int]
        }

        let sentences: [Lenient<Sentence>]
    }

    private static let longestText = 400
    private static let furthestAgreement = 40

    static func holdsJSON(_ answer: String) -> Bool { json(in: answer).map { (try? JSONSerialization.jsonObject(with: $0)) != nil } ?? false }

    static func drafts(in answer: String) -> (points: [Draft], unreadable: Int)? {
        guard let data = json(in: answer), let found = try? JSONDecoder().decode(Points.self, from: data) else { return nil }
        let points = found.points.compactMap(\.value)
        return (points, found.points.count - points.count)
    }

    static func point(from draft: Draft, lines: [Meeting.Line]) -> MeetingNotes.Point? {
        guard let line = lines.first(where: { $0.id == draft.line }), holds(line.text, draft.words) else { return nil }
        let words = draft.words.trimmingCharacters(in: .whitespacesAndNewlines)
        let agreed = draft.agreed.flatMap { agreed in
            lines.contains { $0.id == agreed } && agreed > line.id && agreed - line.id <= furthestAgreement ? agreed : nil
        }
        let kind: MeetingNotes.Point.Kind
        switch draft.kind.lowercased() {
        case "decision": kind = agreed == nil ? .discussed : .decision
        case "discussed": kind = .discussed
        case "task": kind = .task
        case "question": kind = .question
        case "topic": kind = .topic
        default: return nil
        }
        return MeetingNotes.Point(
            id: 0, kind: kind, line: line.id, words: words, text: text(draft.text, from: words), agreed: kind == .decision ? agreed : nil,
            owner: kind == .task ? owner(draft.owner, line: line, words: words) : nil, date: date(draft.date, in: words)
        )
    }

    static func sentences(in answer: String, points: [MeetingNotes.Point]) -> [MeetingNotes.Sentence] {
        guard let data = json(in: answer), let found = try? JSONDecoder().decode(Sentences.self, from: data) else { return [] }
        return found.sentences.compactMap(\.value).compactMap { sentence in
            let sources = sentence.points.compactMap { id in points.first { $0.id == id } }
            let text = clean(sentence.text)
            guard !sources.isEmpty, sources.count == sentence.points.count, isPlain(text),
                  SaidFacts(text).areSaid(in: SaidFacts(sources.map(\.words).joined(separator: "\n")))
            else { return nil }
            return MeetingNotes.Sentence(text: text, points: sentence.points)
        }
    }

    static func holds(_ line: String, _ words: String) -> Bool {
        let wanted = tokens(words)
        guard !wanted.isEmpty else { return false }
        return " \(tokens(line).joined(separator: " ")) ".contains(" \(wanted.joined(separator: " ")) ")
    }

    private static func tokens(_ text: String) -> [String] {
        TextRules.folded(text).split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static func text(_ text: String?, from words: String) -> String {
        let text = clean(text ?? "")
        return isPlain(text) && SaidFacts(text).areSaid(in: SaidFacts(words)) ? text : words
    }

    private static func owner(_ owner: String?, line: Meeting.Line, words: String) -> String? {
        guard let owner = owner.map(clean), !owner.isEmpty else { return nil }
        switch owner.lowercased() {
        case "me": return line.track == .me ? "me" : nil
        case "others": return line.track == .others ? "others" : nil
        default: return holds(words, owner) ? owner : nil
        }
    }

    private static func date(_ date: String?, in words: String) -> String? {
        guard let date = date.map(clean), !date.isEmpty, holds(words, date), !SaidFacts(date).isEmpty else { return nil }
        return date
    }

    private static func isPlain(_ text: String) -> Bool {
        !text.isEmpty && text.count <= longestText && !text.contains("://") && !text.contains("```")
    }

    private static func clean(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.map { $0.properties.generalCategory == .control ? " " : $0 }))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func json(in answer: String) -> Data? {
        guard let first = answer.firstIndex(of: "{"), let last = answer.lastIndex(of: "}"), first < last else { return nil }
        return Data(answer[first...last].utf8)
    }
}
