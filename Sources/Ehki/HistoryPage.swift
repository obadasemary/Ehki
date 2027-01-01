import EhkiCore
import EhkiLibrary
import SwiftUI

struct HistoryPage: View {
    let model: AppModel
    @State private var search = ""
    @State private var opened: Dictation.ID?
    @State private var deleting: Dictation?

    init(model: AppModel, opened: Dictation.ID? = nil) {
        self.model = model
        _opened = State(initialValue: opened)
    }

    private struct Day: Identifiable {
        let id: Date
        var dictations: [Dictation]
    }

    var body: some View {
        PageView(title: "History") {
            HistoryProblem(history: model.history)
            if model.history.limit == .off {
                Notice(text: Text("History is off. New dictations are not kept.")) {
                    Button("Settings…") { model.navigation.go(to: .settings) }
                }
            }
            searchField
            if model.history.found.isEmpty { empty } else { list }
        }
        .task(id: search) {
            if search != model.history.search { try? await Task.sleep(for: .milliseconds(150)) }
            guard !Task.isCancelled else { return }
            model.history.find(search)
        }
        .onAppear { search = model.history.search }
        .confirmationDialog("Delete this dictation?", isPresented: isDeleting, presenting: deleting) { dictation in
            Button("Delete", role: .destructive) { model.history.delete(dictation) }
        } message: { _ in
            Text("It cannot be brought back.")
        }
    }

    private var isDeleting: Binding<Bool> {
        Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.dim).accessibilityHidden(true)
            TextField("Search", text: $search, prompt: Text(verbatim: TextDirection.isolated(String(localized: "Search. Spelling variants of Arabic words match too"))))
                .multilineTextAlignment(.leading)
                .textFieldStyle(.plain)
            if !search.isEmpty {
                Button("Clear search", systemImage: "xmark.circle.fill") { search = "" }
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Palette.dim)
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 11)
        .frame(minHeight: 34)
        .background(Palette.card, in: .rect(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Palette.line))
    }

    private var list: some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            ForEach(days) { day in
                SectionTitle(title(of: day.id))
                Rows {
                    ForEach(day.dictations) { dictation in
                        item(dictation)
                    }
                }
            }
            if model.history.hasMore {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity)
                    .onAppear { model.history.loadMore() }
                    .id(model.history.found.count)
            }
        }
    }

    private func item(_ dictation: Dictation) -> some View {
        let isOpen = opened == dictation.id
        return VStack(alignment: .leading, spacing: 8) {
            Button { opened = isOpen ? nil : dictation.id } label: {
                DictationRow(dictation: dictation, showsListener: isOpen) {
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.system(size: 11)).foregroundStyle(Palette.dim)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? Text("Closes the details") : Text("Shows what was heard, and actions"))
            if isOpen {
                VStack(alignment: .leading, spacing: 2) {
                    Text("As heard").font(.system(size: 12)).foregroundStyle(Palette.dim)
                    Spoken(dictation.heard).textSelection(.enabled)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.background, in: .rect(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.line))
                HStack(spacing: 8) {
                    Button("Copy") { model.copy(dictation.text) }.buttonStyle(.ehkiSmall)
                    Button("Fix a word") { model.navigation.fix(dictation) }.buttonStyle(.ehkiSmall)
                    Button("Delete") { deleting = dictation }.buttonStyle(.ehkiDanger)
                }
            }
        }
    }

    @ViewBuilder
    private var empty: some View {
        if !model.history.search.isEmpty {
            EmptyMessage(symbol: "magnifyingglass", title: Text("Nothing found"), detail: Text("Try another word, or part of one."))
        } else if model.history.hasLoaded, model.history.problem == nil, model.history.limit != .off {
            EmptyMessage(
                symbol: "clock", title: Text("What you say will be here"),
                detail: Text("Only the text and how long it took are kept, on this Mac. The sound of a dictation is never saved.")
            )
        }
    }

    private var days: [Day] {
        model.history.found.reduce(into: []) { days, dictation in
            let day = Calendar.current.startOfDay(for: dictation.date)
            if days.last?.id == day {
                days[days.count - 1].dictations.append(dictation)
            } else {
                days.append(Day(id: day, dictations: [dictation]))
            }
        }
    }

    private func title(of day: Date) -> Text {
        if Calendar.current.isDateInToday(day) { return Text("Today") }
        if Calendar.current.isDateInYesterday(day) { return Text("Yesterday") }
        return Text(day, format: .dateTime.weekday(.wide).day().month(.wide).year())
    }
}
