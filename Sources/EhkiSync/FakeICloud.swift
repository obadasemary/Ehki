#if DEBUG
import EhkiLibrary
import Foundation
import Synchronization

public final class FakeICloud: Sendable {
    public struct Offline: Error {}

    struct Record {
        var content: Data?
        var tag: Int
    }

    struct Inside {
        var zones: [CloudZone: [String: Record]] = [:]
        var changes: [(number: Int, id: CloudID)] = []
        var losses: [(number: Int, zone: CloudZone, loss: CloudLoss)] = []
        var number = 0
        var isFull = false
    }

    let inside = Mutex(Inside())

    public init() {}

    public func names(_ zone: CloudZone) -> Set<String> { inside.withLock { Set($0.zones[zone]?.keys.map(\.self) ?? []) } }
    public func exists(_ zone: CloudZone) -> Bool { inside.withLock { $0.zones[zone] != nil } }
    public func content(_ zone: CloudZone, _ name: String) -> Data? { inside.withLock { $0.zones[zone]?[name]?.content } }
    public func setFull(_ isFull: Bool) { inside.withLock { $0.isFull = isFull } }

    public func put(_ zone: CloudZone, _ name: String, _ content: Data) {
        inside.withLock { inside in
            inside.number += 1
            inside.zones[zone, default: [:]][name] = Record(content: content, tag: inside.number)
            inside.changes.append((inside.number, CloudID(zone, name)))
        }
    }

    public func takeAway(_ zone: CloudZone, _ name: String) {
        inside.withLock { inside in
            inside.number += 1
            inside.zones[zone]?[name] = nil
            inside.changes.append((inside.number, CloudID(zone, name)))
        }
    }

    public func lose(_ zone: CloudZone, _ loss: CloudLoss) {
        inside.withLock { inside in
            inside.number += 1
            inside.zones[zone] = nil
            inside.losses.append((inside.number, zone, loss))
        }
    }
}

public actor FakeCloud: Cloud {
    public enum Moment: Sendable { case beforeStoring, beforeToken, afterSaving }

    @TaskLocal private static var isTelling = false

    private let server: FakeICloud
    private var who: CloudAccount
    private var listener: (any CloudListener)?
    private var zones: Set<CloudZone> = []
    private var token: Int?
    private var tags: [CloudID: Int] = [:]
    private var saves: [CloudID] = []
    private var removals: [CloudID] = []
    private var isOffline = false
    private var crash: Moment?
    private var isDead = false
    private let batch: Int
    public private(set) var sends = 0

    public init(_ server: FakeICloud, account: CloudAccount = .ready("someone"), batch: Int = 250) {
        self.server = server
        who = account
        self.batch = batch
    }

    public func setOffline(_ isOffline: Bool) { self.isOffline = isOffline }
    public func setAccount(_ account: CloudAccount) { who = account }
    public func die(at moment: Moment) { crash = moment }

    private func dies(_ moment: Moment) -> Bool {
        if crash == moment { isDead = true }
        return isDead
    }

    public func account() -> CloudAccount { who }

    public func start(from state: Data?, zones: Set<CloudZone>, listener: any CloudListener) {
        token = state.flatMap { Int(String(decoding: $0, as: UTF8.self)) }
        self.zones = zones
        self.listener = listener
        tags = [:]
        (saves, removals) = ([], [])
    }

    public func stop() { listener = nil }

    public func make(_ zones: Set<CloudZone>) throws {
        guard !isOffline, !isDead else { throw FakeICloud.Offline() }
        server.inside.withLock { inside in
            for zone in zones where inside.zones[zone] == nil { inside.zones[zone] = [:] }
        }
    }

    public func want(saves: [CloudID], removals: [CloudID]) {
        self.saves += saves.filter { !self.saves.contains($0) }
        self.removals += removals.filter { !self.removals.contains($0) }
    }

    private func tell(_ event: CloudEvent) async {
        await Self.$isTelling.withValue(true) { await listener?.handle(event) }
    }

    public func fetch() async throws {
        precondition(!Self.isTelling, "CKSyncEngine stops the app when it is called from its own callback")
        guard !isOffline, !isDead else { throw FakeICloud.Offline() }
        let (start, isNew, zones) = (token ?? 0, token == nil, zones)
        let (found, gone, losses, number) = server.inside.withLock { inside in
            var found: [(CloudItem, Int)] = []
            var gone: [CloudID] = []
            var seen = Set<CloudID>()
            for change in inside.changes.reversed() where change.number > start && zones.contains(change.id.zone) {
                guard seen.insert(change.id).inserted else { continue }
                if let record = inside.zones[change.id.zone]?[change.id.name] {
                    found.append((CloudItem(id: change.id, content: record.content), record.tag))
                } else if !isNew {
                    gone.append(change.id)
                }
            }
            let losses = inside.losses.filter { $0.number > start && !isNew && zones.contains($0.zone) && inside.zones[$0.zone] == nil }
            return (found, gone, losses, inside.number)
        }
        for loss in losses { await tell(.lost(loss.zone, loss.loss)) }
        for start in stride(from: 0, to: found.count, by: batch) {
            if dies(.beforeStoring) { throw FakeICloud.Offline() }
            let part = found[start..<min(start + batch, found.count)]
            for (item, tag) in part { tags[item.id] = tag }
            await tell(.fetched(part.map(\.0)))
        }
        let kept = gone.filter { id in !losses.contains { $0.zone == id.zone } }
        if !kept.isEmpty { await tell(.removed(kept)) }
        if dies(.beforeToken) { throw FakeICloud.Offline() }
        token = number
        await tell(.state(Data(String(number).utf8)))
    }

    public func send() async throws {
        precondition(!Self.isTelling, "CKSyncEngine stops the app when it is called from its own callback")
        guard !isOffline, !isDead else { throw FakeICloud.Offline() }
        sends += 1
        while !saves.isEmpty || !removals.isEmpty {
            let part = Array(saves.prefix(batch))
            saves.removeFirst(part.count)
            let out = removals
            removals = []
            var saved: [CloudItem] = []
            var refused: [CloudItem] = []
            var lost = Set<CloudZone>()
            var isFull = false
            for id in part {
                guard let content = await Self.$isTelling.withValue(true, operation: { await listener?.content(of: id) }) else { continue }
                let tag = tags[id]
                let answer: (refused: Data??, tag: Int?, isLost: Bool, isFull: Bool) = server.inside.withLock { inside in
                    guard inside.zones[id.zone] != nil else { return (nil, nil, true, false) }
                    if inside.isFull { return (nil, nil, false, true) }
                    if let there = inside.zones[id.zone]?[id.name], there.tag != tag { return (.some(there.content), there.tag, false, false) }
                    inside.number += 1
                    inside.zones[id.zone]?[id.name] = FakeICloud.Record(content: content, tag: inside.number)
                    inside.changes.append((inside.number, id))
                    return (nil, inside.number, false, false)
                }
                if answer.isLost { lost.insert(id.zone) }
                isFull = isFull || answer.isFull
                if let there = answer.refused {
                    tags[id] = answer.tag
                    refused.append(CloudItem(id: id, content: there))
                } else if let tag = answer.tag {
                    tags[id] = tag
                    saved.append(CloudItem(id: id, content: content))
                }
            }
            server.inside.withLock { inside in
                for id in out where inside.zones[id.zone]?[id.name] != nil {
                    inside.number += 1
                    inside.zones[id.zone]?[id.name] = nil
                    inside.changes.append((inside.number, id))
                }
            }
            if dies(.afterSaving) { throw FakeICloud.Offline() }
            for zone in lost { await tell(.lost(zone, .deleted)) }
            if !saved.isEmpty { await tell(.saved(saved)) }
            if !out.isEmpty { await tell(.cleared(out)) }
            if isFull {
                await tell(.full)
                return
            }
            if !refused.isEmpty { await tell(.refused(refused)) }
        }
    }

    public func erase(_ zone: CloudZone) throws {
        guard !isOffline, !isDead else { throw FakeICloud.Offline() }
        server.lose(zone, .deleted)
    }
}

public final class FakeSharedKeys: SharedKeys {
    private let keys: Mutex<[SharedKey]>

    public init(_ keys: [SharedKey] = []) { self.keys = Mutex(keys) }

    public func all() -> [SharedKey] { keys.withLock { $0 } }
    public func add(_ key: SharedKey) { keys.withLock { $0.append(key) } }
}
#endif
