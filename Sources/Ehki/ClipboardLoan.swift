import AppKit

@MainActor
final class ClipboardLoan {
    private let board: NSPasteboard
    private var saved: [NSPasteboardItem]?
    private var change: Int?
    private var returning: Task<Void, Never>?

    init(board: NSPasteboard = .general) {
        self.board = board
    }

    func lend(_ text: String, for time: Duration) {
        returning?.cancel()
        returning = nil
        if board.changeCount != change { saved = canRead ? copyOfContents() : nil }
        board.prepareForNewContents(with: .currentHostOnly)
        board.setString(text, forType: .string)
        board.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        board.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        change = board.changeCount
        guard saved != nil else {
            change = nil
            return
        }
        returning = Task { [weak self] in
            try? await Task.sleep(for: time)
            guard !Task.isCancelled else { return }
            self?.giveBack()
        }
    }

    func waitUntilReturned() async {
        await returning?.value
    }

    private func giveBack() {
        if let saved, board.changeCount == change {
            board.clearContents()
            board.writeObjects(saved)
        }
        saved = nil
        change = nil
        returning = nil
    }

    private var canRead: Bool {
        guard #available(macOS 15.4, *) else { return true }
        return board.accessBehavior == .alwaysAllow || board.accessBehavior == .default
    }

    private func copyOfContents() -> [NSPasteboardItem] {
        (board.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }
}
