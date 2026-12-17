import AppKit
import SwiftUI

@MainActor
final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = Model()
    private var panel: NSWindow?
    private var awakeWork: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        makeMainMenu()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            center.addObserver(self, selector: #selector(pause), name: name, object: nil)
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self, selector: #selector(resume), name: name, object: nil)
        }
        model.onThemeChanged = { [weak self] theme in
            self?.applyTheme(theme)
        }
        model.start { [weak self] in self?.show() }
        if model.state == .arranging || model.keyError { show() }
    }

    private func applyTheme(_ theme: ThemeMode) {
        let appearance = NSAppearance(named: theme == .dark ? .darkAqua : .aqua)
        panel?.appearance = appearance
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        model.displaysChanged()
    }
    @objc private func pause() { awakeWork?.cancel(); model.pause() }
    @objc private func resume() {
        awakeWork?.cancel()
        awakeWork = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(750))
            guard !Task.isCancelled else { return }
            self?.model.resume()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        awakeWork?.cancel()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        model.stop()
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func windowDidBecomeKey(_ notification: Notification) { model.refreshLogin() }
    func windowWillClose(_ notification: Notification) {
        model.closeSettings()
    }

    private func makeMainMenu() {
        let root = NSMenu()
        let item = NSMenuItem()
        let menu = NSMenu()
        menu.addItem(withTitle: "折栏设置…", action: #selector(show), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出折栏", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.submenu = menu
        root.addItem(item)
        let edit = NSMenu(title: "编辑")
        edit.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let entry = NSMenuItem()
        entry.submenu = edit
        root.addItem(entry)
        NSApp.mainMenu = root
    }

    @objc func show() {
        model.scan()
        if panel == nil {
            let host = NSHostingController(rootView: Settings(model: model))
            host.safeAreaRegions = []
            host.sizingOptions = [.preferredContentSize, .minSize, .maxSize]
            let window = NSWindow(contentRect: NSRect(origin:.zero, size:host.view.fittingSize),
                                  styleMask:[.titled, .closable, .fullSizeContentView],
                                  backing:.buffered, defer:false)
            window.contentViewController = host
            window.title = "PP FoldBar  ·  折栏"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.titlebarSeparatorStyle = .none
            window.standardWindowButton(.miniaturizeButton)?.isHidden = true
            window.standardWindowButton(.zoomButton)?.isHidden = true
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.setContentSize(host.view.fittingSize)
            window.center()
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            panel = window
        }
        applyTheme(model.theme)
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
    }
}

@main struct FoldBarApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = Delegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
