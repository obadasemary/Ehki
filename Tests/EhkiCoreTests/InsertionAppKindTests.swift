import EhkiCore
import Testing

struct InsertionAppKindTests {
    private func kind(_ bundleID: String?, _ paths: [String]) -> InsertionAppKind {
        InsertionAppKind(bundleID: bundleID, frameworks: { folder in
            let parent = folder.isEmpty ? [] : folder.split(separator: "/").map(String.init)
            let names = paths.map { $0.split(separator: "/").map(String.init) }
                .filter { $0.count > parent.count && Array($0.prefix(parent.count)) == parent }
                .map { $0[parent.count] }
            return Array(Set(names))
        })
    }

    @Test func chatGPTIsFoundByThePakInsideItsRenamedFramework() {
        #expect(kind("com.openai.codex", [
            "Codex Framework.framework/Versions/159.0.8154.113/Resources/chrome_100_percent.pak",
            "Sparkle.framework/Versions/B/Sparkle",
        ]) == .browserBased)
    }

    @Test func zoomIsFoundByItsRendererHelper() {
        #expect(kind("us.zoom.xos", [
            "AnnoUI.bundle", "CptHost.app", "Lottie.framework", "ZoomCefHelper (GPU).app", "ZoomCefHelper (Plugin).app",
            "ZoomCefHelper (Renderer).app", "ZoomCefHelper.app", "ZoomKit.framework",
        ]) == .browserBased)
    }

    @Test func spotifyIsFoundByThePakInAFrameworkWithoutVersions() {
        #expect(kind("com.spotify.client", [
            "Chromium Embedded Framework.framework/Resources/chrome_100_percent.pak",
        ]) == .browserBased)
    }

    @Test func slackIsBrowserBased() {
        #expect(kind("com.tinyspeck.slackmacgap", [
            "Electron Framework.framework/Versions/A/Resources/chrome_100_percent.pak", "Slack Helper (Renderer).app",
        ]) == .browserBased)
    }

    @Test func discordCannotBeRecognised() {
        #expect(kind("com.hnc.Discord", ["Mantle.framework", "ReactiveObjC.framework", "Squirrel.framework"]) == .unrecognised)
    }

    @Test func appWithoutFrameworksCannotBeRecognised() {
        #expect(kind("com.apple.TextEdit", []) == .unrecognised)
        #expect(kind(nil, []) == .unrecognised)
    }

    @Test(arguments: ["com.apple.Safari", "com.google.Chrome"])
    func browsersAreKnownByID(bundleID: String) {
        #expect(kind(bundleID, []) == .browser)
    }

    @Test(arguments: ["com.apple.Terminal", "com.mitchellh.ghostty", "com.googlecode.iterm2", "co.zeit.hyper"])
    func terminalsAreKnownByID(bundleID: String) {
        #expect(kind(bundleID, []) == .terminal)
    }
}
