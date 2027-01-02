import Foundation

extension Outbox {
    @MainActor
    public func handOver(
        keepsHistory: Bool, known: @MainActor () async -> Set<UUID>, add: @MainActor (SaidInKeyboard) -> Void, areSaved: @MainActor () async -> Bool
    ) async {
        let items = waiting()
        guard !items.isEmpty else { return }
        guard keepsHistory else { return remove(Set(items.map(\.id))) }
        let known = await known()
        for item in items where !known.contains(item.id) { add(item) }
        if await areSaved() { remove(Set(items.map(\.id))) }
    }
}
