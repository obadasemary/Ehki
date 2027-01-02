import SwiftUI

struct AppIcon: View {
    let size: Double
    var isBuiltIn = false
    @Environment(\.themeName) private var theme

    var body: some View {
        Image(nsImage: ThemeIcon.named(isBuiltIn ? .standard : theme).picture(size)).accessibilityHidden(true)
    }
}
