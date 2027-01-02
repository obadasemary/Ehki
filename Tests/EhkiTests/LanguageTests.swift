@testable import Ehki
import AppKit
import Foundation
import Testing

@MainActor
struct LanguageTests {
    private static let resources = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Resources")

    private static func table(_ name: String, _ language: String) throws -> [String: Any] {
        let data = try Data(contentsOf: resources.appending(path: "\(language).lproj/\(name)"))
        return try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    private static func blanks(_ text: String) -> Int { text.components(separatedBy: "%@").count }

    @Test(arguments: InterfaceLanguage.shipped.map(\.rawValue))
    func everyTextIsTranslated(language: String) throws {
        for name in ["Localizable.strings", "Localizable.stringsdict", "InfoPlist.strings"] {
            #expect(try Set(Self.table(name, language).keys) == Set(Self.table(name, "en").keys))
        }
        for (key, value) in try Self.table("Localizable.strings", language) {
            let text = try #require(value as? String)
            #expect(!text.isEmpty)
            #expect(Self.blanks(text) == Self.blanks(key), "\(key)")
        }
    }

    @Test func theAppDeclaresEveryLanguageItOffers() throws {
        let data = try Data(contentsOf: Self.resources.appending(path: "Info.plist"))
        let info = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(Set(info["CFBundleLocalizations"] as? [String] ?? []) == Set(InterfaceLanguage.shipped.map(\.rawValue)))
        let folders = try FileManager.default.contentsOfDirectory(at: Self.resources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "lproj" }.map { $0.deletingPathExtension().lastPathComponent }
        #expect(Set(folders) == Set(InterfaceLanguage.shipped.map(\.rawValue)))
    }

    @Test func oneLanguageIsSuggested() {
        func suggested(_ running: String, _ mac: [String], first: Bool = true) -> InterfaceLanguage {
            .suggested(running: running, onTheMac: mac, isFirstTime: first)
        }
        #expect(suggested("en", ["en-US", "ar-US"]) == .arabic)
        #expect(suggested("en", ["en-US"]) == .english)
        #expect(suggested("de", ["de-DE", "en-US"]) == .german)
        #expect(suggested("en", ["en-US", "ar-US"], first: false) == .english)
        #expect(suggested("xx", ["arn"]) == .english)
    }

    @Test func theDockShowsEhkiOnlyWhileItsWindowIsOpenAndAllowed() {
        #expect(Windows.policy(hidesFromDock: false, isOpen: true) == .regular)
        #expect(Windows.policy(hidesFromDock: true, isOpen: true) == .accessory)
        #expect(Windows.policy(hidesFromDock: false, isOpen: false) == .accessory)
    }
}
