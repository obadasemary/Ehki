import SwiftUI

final class AppSettings {
    var theme = ThemeName.sand
    var lightOrDark = LightOrDark.light
}

extension EnvironmentValues {
    @Entry var isWindowVisible = true
}

extension CGContext {
    func markBang(_: CGColor, width _: Double) {}
}
