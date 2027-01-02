@testable import Ehki
import Foundation
import SwiftUI
import Testing

@MainActor
struct ThemeTests {
    typealias Named = (name: String, path: KeyPath<ThemeColors, Int>)

    private static let paths: [Named] = [
        ("page", \.page), ("rail", \.rail), ("card", \.card), ("line", \.line), ("ink", \.ink), ("dim", \.dim), ("accent", \.accent),
        ("link", \.link), ("wash", \.wash), ("voice", \.voice), ("english", \.english), ("blend", \.blend), ("arabic", \.arabic), ("glow", \.glow),
        ("danger", \.danger), ("warning", \.warning), ("warningWash", \.warningWash), ("good", \.good),
    ]

    private static let texts: [(KeyPath<ThemeColors, Int>, KeyPath<ThemeColors, Int>)] = [
        (\.ink, \.page), (\.ink, \.rail), (\.ink, \.card), (\.ink, \.wash), (\.dim, \.page), (\.dim, \.card), (\.link, \.page), (\.link, \.card),
        (\.link, \.wash), (\.page, \.ink), (\.danger, \.card), (\.danger, \.page), (\.warning, \.warningWash), (\.good, \.page), (\.good, \.card),
    ]

    private static let shapes: [KeyPath<ThemeColors, Int>] = [\.english, \.arabic, \.blend, \.accent, \.voice]

    private static func light(_ hex: Int) -> Double {
        let parts = [hex >> 16 & 0xFF, hex >> 8 & 0xFF, hex & 0xFF].map { part in
            let value = Double(part) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
    }

    private static func contrast(_ one: Int, _ other: Int) -> Double {
        let (low, high) = (min(light(one), light(other)), max(light(one), light(other)))
        return (high + 0.05) / (low + 0.05)
    }

    @Test(arguments: ThemeName.allCases, [ColorScheme.light, .dark])
    func everythingIsEasyToSee(name: ThemeName, scheme: ColorScheme) {
        let colors = Theme.named(name).colors(scheme)
        for (front, back) in Self.texts {
            #expect(Self.contrast(colors[keyPath: front], colors[keyPath: back]) >= 4.5, "\(name) \(scheme) \(front) on \(back)")
        }
        for front in Self.shapes {
            for back in [\ThemeColors.page, \.card] {
                #expect(Self.contrast(colors[keyPath: front], colors[keyPath: back]) >= 3, "\(name) \(scheme) \(front) on \(back)")
            }
        }
    }

    @Test func theContrastRuleItselfIsRight() {
        #expect(Self.contrast(0xFFFFFF, 0) == 21)
        #expect(abs(Self.contrast(0x767676, 0xFFFFFF) - 4.54) < 0.01)
    }

    @Test func theColoursAreTheOnesInTheDesign() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "docs/mockups/2027-01-02-redesign/nabra/source/themes.json")
        let design = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: [String: Any]])
        #expect(Set(design.keys) == Set(ThemeName.allCases.map(\.rawValue)))
        for name in ThemeName.allCases {
            for (half, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
                let wanted = try #require(design[name.rawValue]?[half] as? [String: String])
                #expect(wanted.count == Self.paths.count)
                for (key, path) in Self.paths {
                    #expect(wanted[key] == String(format: "#%06X", Theme.named(name).colors(scheme)[keyPath: path]), "\(name) \(half) \(key)")
                }
            }
        }
    }

    @Test func aColourFollowsTheThemeAndTheMac() {
        var environment = EnvironmentValues()
        environment.colorScheme = .light
        #expect(Palette.page.resolve(in: environment) == Color(hex: 0xF6F8FC))
        environment.colorScheme = .dark
        #expect(Palette.page.resolve(in: environment) == Color(hex: 0x0F1526))
        environment.theme = .named(.sand)
        #expect(Palette.page.resolve(in: environment) == Color(hex: 0x211812))
        #expect(Palette.line.resolve(in: environment) == Color(hex: 0x4B392C))
    }

    @Test func theChosenLookIsKept() {
        let suite = "ehki.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        #expect((settings.theme, settings.lightOrDark) == (.nabra, .system))
        (settings.theme, settings.lightOrDark) = (.hibiscus, .dark)
        let later = AppSettings(defaults: defaults)
        #expect((later.theme, later.lightOrDark) == (.hibiscus, .dark))
        defaults.set("gone", forKey: "theme")
        #expect(AppSettings(defaults: defaults).theme == .nabra)
    }

    @Test func theWindowFollowsTheChoiceAndThenTheMacAgain() async throws {
        let suite = "ehki.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.lightOrDark = .dark
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 50, height: 50), styleMask: .titled, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: Color.clear.frame(width: 50, height: 50).themed(settings))
        window.layoutIfNeeded()
        #expect(window.appearance?.name == .darkAqua)
        for (choice, wanted) in [(LightOrDark.light, NSAppearance.Name.aqua), (.system, nil)] {
            settings.lightOrDark = choice
            for _ in 0..<50 where window.appearance?.name != wanted { try await Task.sleep(for: .milliseconds(20)) }
            #expect(window.appearance?.name == wanted)
        }
    }
}
