import EhkiCore
import EhkiLibrary
import SwiftUI

struct FixPage: View {
    let model: AppModel
    let dictation: Dictation
    private let fix: WordFix
    @State private var selection: ClosedRange<Int>?
    @State private var correction = ""
    @State private var spellings: [String] = []
    @State private var remembers = true
    @State private var hasChosen = false
    @FocusState private var isTyping: Bool

    init(model: AppModel, dictation: Dictation, selection: ClosedRange<Int>? = nil, correction: String = "") {
        self.model = model
        self.dictation = dictation
        fix = WordFix(text: dictation.spoken ?? dictation.text, heard: dictation.heard)
        _selection = State(initialValue: selection)
        _correction = State(initialValue: correction)
        let spelling = selection.map { fix.heardAs($0, correction: correction) }
        _spellings = State(initialValue: spelling.map { [$0] } ?? [])
        _remembers = State(initialValue: spelling.map { !SystemDictionary.isOrdinary($0) } ?? true)
    }

    var body: some View {
        PageView(title: "Fix a word") {
            Text("Click the word that is wrong. Hold Shift to choose several.").font(.system(size: 13)).foregroundStyle(Palette.dim)
            if dictation.spoken != nil {
                Text("This is what you said. Fixing it helps next time, and the English already written does not change.")
                    .font(.system(size: 13)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
            }
            sentence
            if selection != nil { form }
            HStack {
                Spacer()
                Button("Cancel") { model.navigation.finishFixing() }.buttonStyle(.ehki).keyboardShortcut(.cancelAction)
                Button("Fix", action: save).buttonStyle(.ehkiMain).keyboardShortcut(.defaultAction).disabled(result == nil)
            }
        }
        .onChange(of: correction) { suggestSpelling() }
    }

    private var sentence: some View {
        WordButtons(fix: fix, selection: selection, choose: choose).frame(maxWidth: .infinity, alignment: .leading).card()
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            Field("It should be", isFocused: isTyping) {
                TextField("It should be", text: $correction).textFieldStyle(.plain).multilineTextAlignment(.leading).focused($isTyping).onSubmit(save)
            }
            if let result {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Result").font(.system(size: 12)).foregroundStyle(Palette.dim)
                    Spoken(result).font(.system(size: 16))
                }
                .card()
            }
            Toggle("Remember it next time", isOn: Binding(get: { remembers }, set: { remembers = $0; hasChosen = true }))
                .toggleStyle(.switch).tint(Palette.accent)
            if remembers { SpellingsField(spellings: $spellings) }
            OrdinaryWarning(spellings: spellings)
        }
    }

    private var result: String? {
        guard let selection, !correction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let result = fix.fixed(selection, correction: correction)
        return result == fix.text ? nil : result
    }

    private func choose(_ index: Int) {
        if let selection, adds(index, to: selection) {
            self.selection = min(selection.lowerBound, index)...max(selection.upperBound, index)
        } else {
            selection = index...index
            correction = ""
        }
        hasChosen = false
        suggestSpelling()
        isTyping = true
    }

    private func adds(_ index: Int, to selection: ClosedRange<Int>) -> Bool {
        #if os(macOS)
        NSEvent.modifierFlags.contains(.shift)
        #else
        index == selection.lowerBound - 1 || index == selection.upperBound + 1
        #endif
    }

    private func suggestSpelling() {
        guard let selection else { return }
        let suggestion = fix.heardAs(selection, correction: correction)
        spellings = [suggestion] + spellings.dropFirst().filter { $0 != suggestion && !hasChosen }
        if !hasChosen { remembers = !SystemDictionary.isOrdinary(suggestion) }
    }

    private func save() {
        guard let result else { return }
        if remembers { model.remember(fix.written(correction), heard: spellings) }
        var fixed = dictation
        if fixed.spoken == nil { fixed.text = result } else { fixed.spoken = result }
        model.history.update(fixed)
        model.navigation.finishFixing()
    }
}

@MainActor
enum SystemDictionary {
    static func isOrdinary(_ spelling: String) -> Bool {
        OrdinaryWords.contains(spelling) { word in
            #if os(macOS)
            NSSpellChecker.shared.checkSpelling(
                of: word, startingAt: 0, language: "ar", wrap: false, inSpellDocumentWithTag: 0, wordCount: nil
            ).location == NSNotFound
            #else
            UITextChecker.availableLanguages.contains { $0.hasPrefix("ar") } && UITextChecker().rangeOfMisspelledWord(
                in: word, range: NSRange(location: 0, length: word.utf16.count), startingAt: 0, wrap: false, language: "ar"
            ).location == NSNotFound
            #endif
        }
    }
}

struct OrdinaryWarning: View {
    let spellings: [String]

    var body: some View {
        ForEach(spellings.filter(SystemDictionary.isOrdinary), id: \.self) { word in
            Notice(Text("“\(word)” is also an ordinary Arabic word. If Ehki remembers it, it changes every time you say it."))
        }
    }
}

struct Field<Content: View>: View {
    let title: LocalizedStringKey
    let isFocused: Bool
    let content: Content

    init(_ title: LocalizedStringKey, isFocused: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.isFocused = isFocused
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12)).foregroundStyle(Palette.dim)
            content
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                .field(isFocused: isFocused)
        }
    }
}

struct SpellingsField: View {
    @Binding var spellings: [String]
    @FocusState private var isTyping: Bool
    @State private var another = ""

    var body: some View {
        Field("Heard as", isFocused: isTyping) {
            Wrap(spacing: 6) {
                ForEach(spellings, id: \.self) { spelling in
                    HStack(spacing: 5) {
                        Text(verbatim: spelling)
                        Button("Remove \(spelling)", systemImage: "xmark") { spellings.removeAll { $0 == spelling } }
                            .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 9)).foregroundStyle(Palette.dim)
                    }
                    .font(.system(size: 13))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Palette.wash, in: .rect(cornerRadius: 6))
                }
                TextField("Another spelling", text: $another, prompt: Text("+ Another spelling"))
                    .textFieldStyle(.plain).multilineTextAlignment(.leading).frame(width: 150).focused($isTyping).onSubmit(add)
                    .onChange(of: another) { if another.contains(where: { "،,".contains($0) }) { add() } }
            }
        }
        .onDisappear(perform: add)
    }

    private func add() {
        for spelling in another.split(whereSeparator: { "،,".contains($0) }) {
            let spelling = spelling.trimmingCharacters(in: .whitespaces)
            if !spelling.isEmpty, !spellings.contains(spelling) { spellings.append(spelling) }
        }
        another = ""
    }
}

struct Wrap: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        for (subview, point) in zip(subviews, arrange(subviews, width: bounds.width).points) {
            subview.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var height: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += height + spacing
                height = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            height = max(height, size.height)
            widest = max(widest, x - spacing)
        }
        return (points, CGSize(width: widest, height: y + height))
    }
}

private struct WordButtons: View {
    private struct Mark: TextAttribute { let id: Int }

    private struct Spot: Identifiable {
        let id: Int
        var frame: CGRect
    }

    let fix: WordFix
    let selection: ClosedRange<Int>?
    let choose: (Int) -> Void

    var body: some View {
        words
            .font(.system(size: 18))
            .lineSpacing(12)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 2)
            .accessibilityHidden(true)
            .backgroundPreferenceValue(Text.LayoutKey.self) { layouts in
                GeometryReader { space in
                    ForEach(spots(in: layouts, space).filter { selection?.contains($0.id) == true }) { spot in
                        RoundedRectangle(cornerRadius: 5).fill(Palette.wash)
                            .strokeBorder(Palette.accent, lineWidth: 1.5)
                            .frame(width: spot.frame.width + 5, height: spot.frame.height + 4)
                            .position(x: spot.frame.midX, y: spot.frame.midY)
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
            }
            .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                GeometryReader { space in
                    ForEach(spots(in: layouts, space)) { spot in
                        Button { choose(spot.id) } label: { Color.clear.contentShape(.rect) }
                            .buttonStyle(.plain)
                            #if os(macOS)
                            .pointerStyle(.link)
                            #endif
                            .frame(width: spot.frame.width + 4, height: spot.frame.height + 8)
                            .position(x: spot.frame.midX, y: spot.frame.midY)
                            .accessibilityLabel(Text(verbatim: fix.tokens[spot.id].text))
                            .accessibilityAddTraits(selection?.contains(spot.id) == true ? .isSelected : [])
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
            }
    }

    private var words: Text {
        var sentence = Text(verbatim: TextDirection(of: fix.text) == .rightToLeft ? "\u{2067}" : "\u{2066}")
        var end = fix.text.startIndex
        for token in fix.tokens {
            let isChosen = selection?.contains(token.id) == true
            let word = Text(verbatim: token.text).foregroundStyle(isChosen ? Palette.link : Palette.ink)
            sentence = sentence + Text(verbatim: String(fix.text[end..<token.range.lowerBound]))
                + (token.isJoiner ? word : word.customAttribute(Mark(id: token.id)))
            end = token.range.upperBound
        }
        return sentence + Text(verbatim: String(fix.text[end...]) + "\u{2069}")
    }

    private func spots(in layouts: Text.LayoutKey.Value, _ space: GeometryProxy) -> [Spot] {
        var spots: [Int: CGRect] = [:]
        for anchored in layouts {
            let origin = space[anchored.origin]
            for run in anchored.layout.flatMap(\.self) {
                guard let id = run[Mark.self]?.id else { continue }
                let frame = run.typographicBounds.rect.offsetBy(dx: origin.x, dy: origin.y)
                spots[id] = spots[id]?.union(frame) ?? frame
            }
        }
        return spots.map { Spot(id: $0.key, frame: $0.value) }.sorted { $0.id < $1.id }
    }
}
