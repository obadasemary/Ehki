import EhkiCore
import EhkiTranslation
import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class ToolUpdate {
    enum State: Equatable {
        case idle
        case updating
        case updated
        case unchanged
        case failed(ProgramUpdateProblem)
    }

    private static let day: TimeInterval = 86_400

    private(set) var state = State.idle
    private(set) var installed: InstalledProgram?
    private(set) var newest: ProgramVersion?

    private let updater: any ProgramUpdating
    private let defaults: UserDefaults
    private let name: String
    private let now: () -> Date
    private var isLooking = false
    private var work: Task<Void, Never>?

    init(_ id: TranslatorID, updater: any ProgramUpdating, defaults: UserDefaults, now: @escaping () -> Date = { .now }) {
        self.updater = updater
        self.defaults = defaults
        self.now = now
        name = id.rawValue
    }

    var offered: ProgramVersion? {
        guard state != .updating, let installed, let newest, newest > installed.version, newest.description != defaults.string(forKey: key(.refused)) else {
            return nil
        }
        return newest
    }

    var command: String? { installed.flatMap(updater.command) }

    func look() async {
        guard !isLooking, state != .updating else { return }
        isLooking = true
        defer { isLooking = false }
        guard let found = try? await updater.installed(), state != .updating else { return }
        if found != installed { state = .idle }
        installed = found
        let page = updater.newestPage(for: found).absoluteString
        let isSamePage = defaults.string(forKey: key(.page)) == page
        newest = isSamePage ? defaults.string(forKey: key(.newest)).flatMap(ProgramVersion.init) : nil
        guard !isSamePage || !wasCheckedToday else { return }
        do {
            save(try await updater.newest(for: found), from: page)
        } catch ProgramUpdateProblem.failed {
            save(newest, from: page)
        } catch {}
        if offered != nil, state == .updated || state == .unchanged { state = .idle }
    }

    private var wasCheckedToday: Bool {
        guard let last = defaults.object(forKey: key(.checkedAt)) as? Date else { return false }
        return (0..<Self.day).contains(now().timeIntervalSince(last))
    }

    private func save(_ version: ProgramVersion?, from page: String) {
        newest = version
        defaults.set(now(), forKey: key(.checkedAt))
        defaults.set(page, forKey: key(.page))
        defaults.set(version?.description, forKey: key(.newest))
    }

    func start(then finish: @escaping () async -> Void) {
        guard state != .updating, let installed, command != nil else { return }
        let wanted = newest
        state = .updating
        work = Task {
            do {
                let version = try await updater.update(installed)
                self.installed = InstalledProgram(program: installed.program, version: version, owner: installed.owner)
                if version > installed.version {
                    state = .updated
                } else {
                    defaults.set(wanted?.description, forKey: key(.refused))
                    state = .unchanged
                }
                await finish()
            } catch {
                state = .failed(error as? ProgramUpdateProblem ?? .failed)
            }
            work = nil
        }
    }

    func waitUntilDone() async { await work?.value }

    func forget() {
        guard state != .updating else { return }
        state = .idle
        installed = nil
        newest = nil
        for key in Key.allCases { defaults.removeObject(forKey: self.key(key)) }
    }

    private enum Key: String, CaseIterable { case checkedAt, page, newest, refused }
    private func key(_ key: Key) -> String { "\(name).update.\(key.rawValue)" }
}

#if os(macOS)
struct ToolUpdateRow: View {
    let account: TranslationAccount
    let update: ToolUpdate

    var body: some View {
        switch update.state {
        case .updating:
            UpdateRow(text: Text("Updating… This can take a few minutes, and you can close this window.")) { ProgressView().controlSize(.small) }
        case .updated:
            UpdateRow(text: Text("Updated to version \(update.installed?.version.description ?? "")."), symbol: "checkmark.circle") { EmptyView() }
        case .unchanged:
            UpdateRow(text: Text("Its own updater has nothing newer to install yet."), symbol: "checkmark.circle") { EmptyView() }
        case .failed(.offline):
            UpdateRow(text: Text("There is no internet connection. Try again when you are online."), isProblem: true) { again }
        case .failed(.failed):
            UpdateRow(
                text: Text("\(account.id.name) was not updated. Try again, or run this in Terminal:") + Text(verbatim: "\n")
                    + Text(verbatim: "\u{2066}\(update.command ?? "")\u{2069}").font(.system(size: 12, design: .monospaced)),
                isProblem: true
            ) { again }
            .textSelection(.enabled)
        case .idle:
            if let version = update.offered?.description { offer(version) }
        }
    }

    private var again: some View { Button("Try again") { account.updateTool() } }

    @ViewBuilder
    private func offer(_ version: String) -> some View {
        if update.command != nil {
            UpdateRow(text: Text("Version \(version) is available.")) { Button("Update") { account.updateTool() } }
        } else if update.installed?.owner == .claudeApp {
            UpdateRow(text: Text("Version \(version) is available. This copy belongs to the Claude app, which updates it in its own time.")) {
                Button("Open Claude") { account.openClaudeApp() }
            }
        } else {
            UpdateRow(text: Text("Version \(version) is available. Update it the same way you installed it.")) { EmptyView() }
        }
    }
}
#endif
