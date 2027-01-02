import AppKit

@main
struct Icon {
    static func main() throws {
        let folder = URL(filePath: CommandLine.arguments[1])
        let set = folder.appending(path: "Ehki.iconset")
        try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                try write(.standard, size * scale, to: set.appending(path: "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
            }
        }
        let themes = folder.appending(path: "themes")
        try FileManager.default.createDirectory(at: themes, withIntermediateDirectories: true)
        for theme in ThemeName.allCases { try write(theme, 512, to: themes.appending(path: "\(theme.rawValue).png")) }
    }

    private static func write(_ theme: ThemeName, _ side: Int, to file: URL) throws {
        try ThemeIcon.named(theme).bitmap(side).representation(using: .png, properties: [:])!.write(to: file)
    }
}
