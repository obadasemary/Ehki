import CloudKit
import EhkiCore
@testable import EhkiLibrary
@testable import EhkiSync
import Foundation
import Testing

struct CloudKitTests {
    @Test func rightsNeedCloudKitAContainerAndAKeychainGroup() {
        let all: [String: Any] = [
            "com.apple.developer.icloud-services": ["CloudKit"], "com.apple.developer.icloud-container-identifiers": ["iCloud.example"],
            "keychain-access-groups": ["TEAM.example"],
        ]
        let rights = CloudRights { all[$0] }
        #expect(rights?.container == "iCloud.example" && rights?.keychainGroup == "TEAM.example")
        for key in all.keys { #expect(CloudRights { $0 == key ? nil : all[$0] } == nil) }
        #expect(CloudRights.ofThisApp() == nil)
    }

    @Test func theKeychainSwitchIsReadOrUnknown() {
        func accounts(_ service: [String: Any]) -> [[String: Any]] { [["Services": [["Name": "CLOUDDESKTOP", "Enabled": true], service]]] }
        #expect(KeychainSwitch.isOn(in: accounts(["Name": "KEYCHAIN_SYNC", "Enabled": true])) == true)
        #expect(KeychainSwitch.isOn(in: accounts(["Name": "KEYCHAIN_SYNC", "Enabled": false])) == false)
        #expect(KeychainSwitch.isOn(in: accounts(["Name": "KEYCHAIN_SYNC"])) == nil)
        #expect(KeychainSwitch.isOn(in: accounts([:])) == nil)
        #expect(KeychainSwitch.isOn(in: nil) == nil && KeychainSwitch.isOn(in: "odd") == nil)
    }

    @Test func aRecordHoldsOnlyEncryptedContent() throws {
        let files = URL.temporaryDirectory.appending(path: "ehki-files-\(UUID().uuidString)")
        let record = try CloudKitCloud.record(CloudID(.history, "dictation-1"), Data("text".utf8), tag: nil, files: files)
        #expect(record.recordType == "Item" && record.recordID.zoneID.zoneName == "History" && record.recordID.recordName == "dictation-1")
        #expect(record["content"] == nil)
        #expect(record.encryptedValues.allKeys() == ["content"])
        #expect(CloudKitCloud.item(record) == CloudItem(id: CloudID(.history, "dictation-1"), content: Data("text".utf8)))
        let again = try CloudKitCloud.record(CloudID(.history, "dictation-1"), Data("new".utf8), tag: CloudKitCloud.tag(record), files: files)
        #expect(!FileManager.default.fileExists(atPath: files.path))
        #expect(again.recordID == record.recordID && CloudKitCloud.item(again)?.content == Data("new".utf8))
    }

    @Test(arguments: [0, 1, 200_000, 200_001, 999_000, 1_100_000, 12_000_000])
    func aRecordStaysUnderTheLimitAtAnySize(count: Int) throws {
        let files = URL.temporaryDirectory.appending(path: "ehki-files-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: files) }
        let content = Data((0..<count).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        let id = CloudID(.meetings, "meeting-1")
        let record = try CloudKitCloud.record(id, content, tag: nil, files: files)
        #expect((record.encryptedValues["content"] as? Data ?? Data()).count <= 200_000)
        #expect((record["file"] is CKAsset) == (count > 200_000))
        #expect(CloudKitCloud.item(record) == CloudItem(id: id, content: content))
        if count > 200_000 {
            record.encryptedValues["content"] = nil
            #expect(CloudKitCloud.item(record)?.content == content)
        }
        let small = try CloudKitCloud.record(id, Data("small".utf8), tag: CloudKitCloud.tag(record), files: files)
        #expect(CloudKitCloud.item(small)?.content == Data("small".utf8))
        guard count > 200_000 else { return }
        try FileManager.default.removeItem(at: files)
        #expect(CloudKitCloud.item(record) == nil)
    }

    @Test func onlyTheZonesTurnedOnAreTaken() throws {
        let ours = try CloudKitCloud.record(CloudID(.history, "dictation-1"), Data("text".utf8), tag: nil, files: .temporaryDirectory)
        let newer = CKRecord(recordType: "Item", recordID: CKRecord.ID(recordName: "one", zoneID: CKRecordZone.ID(zoneName: "Later")))
        #expect(CloudKitCloud.wanted([newer, ours], in: [.history, .shared]) == [ours])
        #expect(CloudKitCloud.wanted([newer, ours], in: [.meetings]).isEmpty)
    }

    @Test func onlyRefusedRecordsAreSentAgainAtOnce() {
        func error(_ parts: [CKError.Code]) -> CKError {
            let errors = Dictionary(uniqueKeysWithValues: parts.enumerated().map { (CKRecord.ID(recordName: "\($0)") as AnyHashable, CKError($1) as Error) })
            return CKError(_nsError: NSError(domain: CKErrorDomain, code: CKError.Code.partialFailure.rawValue, userInfo: [CKPartialErrorsByItemIDKey: errors]))
        }
        #expect(CloudKitCloud.wereOnlyRefused(error([.serverRecordChanged, .serverRecordChanged])))
        #expect(!CloudKitCloud.wereOnlyRefused(error([.serverRecordChanged, .quotaExceeded])))
        #expect(!CloudKitCloud.wereOnlyRefused(error([])) && !CloudKitCloud.wereOnlyRefused(CKError(.serverRecordChanged)))
    }

    @Test func aLostZoneTellsWhy() {
        func error(_ code: CKError.Code, _ info: [String: Any] = [:]) -> CKError { CKError(_nsError: NSError(domain: CKErrorDomain, code: code.rawValue, userInfo: info)) }
        #expect(CloudKitCloud.loss(error(.zoneNotFound)) == .deleted)
        #expect(CloudKitCloud.loss(error(.userDeletedZone)) == .deleted)
        #expect(CloudKitCloud.loss(error(.zoneNotFound, [CKErrorUserDidResetEncryptedDataKey: NSNumber(value: true)])) == .keysReset)
        #expect(CloudKitCloud.loss(error(.networkFailure)) == nil)
    }

    @Test func aSharedDictationOpensOnlyWithItsKeyAndName() throws {
        let item = Dictation(
            text: "صباح الخير", heard: "صباح الخير", spoken: "x", appName: "Notes", appBundleID: "a", listener: .tinyASR, speakingTime: 2, waitingTime: 1,
            origin: Origin(device: "one", day: "2027-01-02")
        )
        let key = SharedKey()
        let sealed = try key.seal(item)
        #expect(key.open(sealed, id: item.id) == item)
        #expect(key.open(sealed, id: UUID()) == nil)
        #expect(SharedKey().open(sealed, id: item.id) == nil)
    }

    @Test(arguments: ["Africa/Cairo", "America/Los_Angeles", "Pacific/Auckland"])
    func aDayIsCountedOnceInAnyTimeZone(name: String) throws {
        let (home, here) = (try #require(TimeZone(identifier: "Africa/Cairo")), try #require(TimeZone(identifier: name)))
        let item = Dictation(date: Date(timeIntervalSince1970: 1_798_840_000), text: "one two", heard: "", appName: nil, appBundleID: nil, listener: .tinyASR)
        let tally = Tally(item)
        let old = Origin(device: "other", day: "2026-12-30")
        let mine = SharedTotals(device: "mine", zone: home, days: [:]).origin(of: tally)
        var two = DayTotal([tally])
        two.add(tally)
        let totals = SharedTotals(device: "mine", zone: home, days: [mine: two, old: DayTotal([tally])])
        let all = totals.joined(with: [tally], now: here)
        #expect(all.reduce(0) { $0 + $1.dictations } == 3 && all.reduce(0) { $0 + $1.words } == 6)
        #expect(totals.joined(with: [tally], onlyHere: true, now: here).reduce(0) { $0 + $1.dictations } == 2)
        let day = try #require(all.first { $0.origin == old })
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = here
        #expect(calendar.component(.day, from: day.date) == 30)
    }

    @Test func aWordKeepsItsIdentityWhenChanged() {
        var words = [Word(written: "deploy", heard: ["ديبلوي"])]
        let id = words[0].id
        words.remember("deploy", heard: ["دبلوي"])
        #expect(words.count == 1 && words[0].id == id && words[0].heard.count == 2)
    }
}
