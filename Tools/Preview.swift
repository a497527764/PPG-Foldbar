import SwiftUI

@main struct Preview {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let name = "FoldBar.preview." + UUID().uuidString
        let prefs = UserDefaults(suiteName:name)!
        defer { prefs.removePersistentDomain(forName:name) }
        let model = Model(defaults:prefs)
        for (n, theme) in [ThemeMode.light, ThemeMode.dark].enumerated() {
            model.theme = theme
            model.scan()
            let view = Settings(model: model)
                .environment(\.colorScheme, theme == .dark ? .dark : .light)
                .environment(\.locale, Locale(identifier: "zh_CN"))
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            if let im = renderer.cgImage,
               let data = NSBitmapImageRep(cgImage: im).representation(using: .png, properties: [:]) {
                print(theme.rawValue, im.width, im.height)
                try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1] + "/ui_\(theme.rawValue).png"))
            }
        }
    }
}
