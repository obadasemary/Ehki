import Foundation

public enum InsertionAppKind: Equatable, Sendable {
    case browserBased
    case browser
    case terminal
    case unrecognised

    private static let browserIDs: Set<String> = [
        "com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox", "company.thebrowser.Browser", "company.thebrowser.dia",
        "com.microsoft.edgemac", "com.brave.Browser", "com.operasoftware.Opera", "com.vivaldi.Vivaldi", "app.zen-browser.zen",
    ]

    private static let terminalIDs: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "dev.warp.Warp-Stable", "dev.warp.Warp-Preview", "net.kovidgoyal.kitty",
        "org.alacritty", "com.github.wez.wezterm", "co.zeit.hyper", "org.tabby", "com.raphaelamorim.rio",
    ]

    public init(bundleID: String?, frameworks list: (String) -> [String]) {
        if let bundleID, Self.browserIDs.contains(bundleID) {
            self = .browser
            return
        }
        if let bundleID, Self.terminalIDs.contains(bundleID) {
            self = .terminal
            return
        }
        let names = list("")
        let isBrowserBased = names.contains { $0.hasSuffix(" (Renderer).app") } || names.contains { name in
            guard name.hasSuffix(".framework") else { return false }
            let folders = [name] + list("\(name)/Versions").filter { $0 != "Current" }.map { "\(name)/Versions/\($0)" }
            return folders.contains { list("\($0)/Resources").contains("chrome_100_percent.pak") }
        }
        self = isBrowserBased ? .browserBased : .unrecognised
    }
}
