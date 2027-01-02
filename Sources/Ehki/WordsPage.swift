import EhkiCore
import SwiftUI
import UniformTypeIdentifiers

struct WordsPage: View {
    let model: AppModel
    @State private var editing: Word?
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var message: Text?

    init(model: AppModel, editing: Word? = nil) {
        self.model = model
        _editing = State(initialValue: editing)
    }

    var body: some View {
        PageView(title: "Words") {
            Button("Add a word") { editing = Word(written: "", heard: []) }.buttonStyle(.ehkiMain).disabled(editing != nil)
        } content: {
            if model.words.saveFailed { Notice(Text("Your words could not be saved.")) }
            if let editing {
                WordEditor(word: editing, isNew: !model.words.words.contains { $0.id == editing.id }, save: save) { self.editing = nil }
                    .id(editing.id)
            }
            SectionTitle("Your words")
            own
            SectionTitle("Word packs")
            Rows {
                ForEach(WordPack.all) { pack in
                    Toggle(isOn: Binding(get: { model.settings.packs.contains(pack.id) }, set: { model.settings.set(pack.id, on: $0) })) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(pack.title).fontWeight(.semibold)
                            Text(verbatim: "\u{2066}\(pack.sample)…\u{2069}").font(.system(size: 12)).foregroundStyle(Palette.dim)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .toggleStyle(.switch)
                    .tint(Palette.accent)
                }
            }
            HStack(spacing: 8) {
                Button("Export…") { isExporting = true }.disabled(model.words.words.isEmpty)
                    .fileExporter(
                        isPresented: $isExporting, document: WordFile(words: model.words.words), contentType: .json,
                        defaultFilename: String(localized: "Ehki words", bundle: AppLanguage.bundle)
                    ) { result in
                        if case .failure = result { message = Text("The file could not be saved.") }
                    }
                Button("Import…") { isImporting = true }
                    .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json], onCompletion: read)
                message.font(.system(size: 12)).foregroundStyle(Palette.dim)
            }
            .buttonStyle(.ehkiSmall)
        }
    }

    @ViewBuilder
    private var own: some View {
        if model.words.words.isEmpty {
            EmptyMessage(
                symbol: "character.book.closed", title: Text("No words of your own yet"),
                detail: Text("Add a name or a term that gets written wrong.")
            )
        } else {
            Rows {
                ForEach(model.words.words) { word in
                    HStack(spacing: 12) {
                        Text(verbatim: TextDirection.isolated(word.written)).fontWeight(.semibold).foregroundStyle(Palette.ink)
                        Spacer(minLength: 8)
                        Text(verbatim: TextDirection.isolated(word.heard.joined(separator: "، ")))
                            .font(.system(size: 13)).foregroundStyle(Palette.dim)
                        Button("Edit \(word.written)", systemImage: "pencil") { editing = word }
                        Button("Delete \(word.written)", systemImage: "trash") { model.words.words.removeAll { $0.id == word.id } }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(Palette.dim)
                }
            }
        }
    }

    private func save(_ word: Word) {
        model.words.words.replace(word)
        editing = nil
    }

    private func read(_ result: Result<URL, any Error>) {
        do {
            let url = try result.get()
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            let imported = try Word.decode(Data(contentsOf: url))
            var words = model.words.words
            let count = words.merge(imported)
            if count > 0 { model.words.words = words }
            message = Text("\(count) words added or changed")
        } catch {
            message = Text("This file is not an Ehki word list.")
        }
    }
}

extension WordPack {
    var title: LocalizedStringKey {
        switch id {
        case .developer: "Developer"
        case .work: "Work and meetings"
        case .design: "Design"
        }
    }

    var sample: String {
        switch id {
        case .developer: "merge, build, commit"
        case .work: "deadline, feedback, follow up"
        case .design: "padding, mockup, layout"
        }
    }
}

struct WordFile: FileDocument {
    static let readableContentTypes = [UTType.json]
    let data: Data

    init(words: [Word]) {
        data = (try? Word.encode(words)) ?? Data()
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration _: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct WordEditor: View {
    let word: Word
    let isNew: Bool
    let save: (Word) -> Void
    let cancel: () -> Void
    @State private var written: String
    @State private var heard: [String]
    @FocusState private var isTyping: Bool

    init(word: Word, isNew: Bool, save: @escaping (Word) -> Void, cancel: @escaping () -> Void) {
        self.word = word
        self.isNew = isNew
        self.save = save
        self.cancel = cancel
        _written = State(initialValue: word.written)
        _heard = State(initialValue: word.heard)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isNew ? "Add a word" : "Edit a word").fontWeight(.semibold)
            Field("Write it as", isFocused: isTyping) {
                TextField("Write it as", text: $written, prompt: Text(verbatim: "Kubernetes")).textFieldStyle(.plain)
                    .multilineTextAlignment(.leading).focused($isTyping)
            }
            SpellingsField(spellings: $heard)
            Text("Type how it gets written wrong, then press Return.").font(.system(size: 12)).foregroundStyle(Palette.dim)
            OrdinaryWarning(spellings: heard)
            HStack {
                Spacer()
                Button("Cancel", action: cancel).buttonStyle(.ehki).keyboardShortcut(.cancelAction)
                Button("Save") { save(Word(id: word.id, written: written, heard: heard)) }.buttonStyle(.ehkiMain)
                    .disabled(written.trimmingCharacters(in: .whitespaces).isEmpty || heard.isEmpty)
            }
        }
        .card()
        .onAppear { isTyping = true }
    }
}
