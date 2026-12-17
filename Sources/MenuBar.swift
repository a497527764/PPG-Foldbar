import AppKit
import SwiftUI

private struct BeaconView: View {
    @State private var pulse = false
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "arrowtriangle.up.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color(hex: 0x111113))
                .scaleEffect(pulse ? 1.18 : 0.92)
            HStack(spacing: 6) {
                Circle()
                    .fill(.white)
                    .frame(width: 7, height: 7)
                    .scaleEffect(pulse ? 1.3 : 0.85)
                Text("PP FoldBar 箭头在这里 · 按住 ⌘ 可拖动")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color(hex: 0x111113, alpha: 0.95), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 1))
            .shadow(color: .black.opacity(0.32), radius: 10, y: 4)
        }
        .padding(.bottom, 6)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

@MainActor
final class MenuBar: NSObject {
    var settings: (() -> Void)?
    var arrange: (() -> Void)?
    var clickedHandle: (() -> Void)?
    var switchMode: ((LayoutMode) -> Void)?
    var locate: (() -> Void)?
    var quit: (() -> Void)?
    var stateProvider: (() -> (Presentation, LayoutMode, Int))?

    private static let autosaveKey = "PPFoldBar.Handle"
    private let handle: NSStatusItem
    private var lastClick: NSPoint?
    private var beaconPanel: NSPanel?
    private var pulseTask: Task<Void, Never>?

    override init() {
        // Suggest placing the arrow near system items on first launch so it avoids the notch.
        UserDefaults.standard.register(defaults: [
            "NSStatusItem Preferred Position \(Self.autosaveKey)": 265.0
        ])
        handle = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        handle.autosaveName = Self.autosaveKey
        handle.behavior = []
        handle.isVisible = true
        if let button = handle.button {
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        }
    }

    @objc private func clicked() {
        // An action forwarded by MenuBarAgent may look like a primary click.
        let modifiers = NSEvent.modifierFlags
        let event = NSApp.currentEvent?.type
        if modifiers.contains(.command) { return }
        if event == .rightMouseDown || event == .rightMouseUp ||
            NSEvent.pressedMouseButtons & 2 != 0 || modifiers.contains(.control) {
            showContextMenu()
        } else if modifiers.contains(.option) {
            arrange?()
        } else {
            lastClick = NSEvent.mouseLocation
            clickedHandle?()
        }
    }

    private func showContextMenu() {
        guard let button = handle.button else { settings?(); return }
        let (state, mode, count) = stateProvider?() ?? (.collapsed, .drawer, 0)
        let menu = NSMenu()

        let toggleTitle = state == .arranging ? "完成整理" : (state.isOpen ? "收起图标" : "展开图标（\(count) 个）")
        let toggleItem = NSMenuItem(title: toggleTitle, action: #selector(menuToggle), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        let arrangeItem = NSMenuItem(title: "整理图标…", action: #selector(menuArrange), keyEquivalent: "")
        arrangeItem.target = self
        menu.addItem(arrangeItem)

        menu.addItem(.separator())

        let drawerItem = NSMenuItem(title: "下方浮栏", action: #selector(menuSelectDrawer), keyEquivalent: "")
        drawerItem.target = self
        drawerItem.state = mode == .drawer ? .on : .off
        menu.addItem(drawerItem)

        let inlineItem = NSMenuItem(title: "原位展开", action: #selector(menuSelectInline), keyEquivalent: "")
        inlineItem.target = self
        inlineItem.state = mode == .inline ? .on : .off
        menu.addItem(inlineItem)

        menu.addItem(.separator())

        let locateItem = NSMenuItem(title: "高亮定位箭头", action: #selector(menuLocate), keyEquivalent: "")
        locateItem.target = self
        menu.addItem(locateItem)

        let settingsItem = NSMenuItem(title: "PP FoldBar 设置…", action: #selector(menuSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 PP FoldBar", action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func menuToggle() {
        lastClick = NSEvent.mouseLocation
        clickedHandle?()
    }
    @objc private func menuArrange() { arrange?() }
    @objc private func menuSelectDrawer() { switchMode?(.drawer) }
    @objc private func menuSelectInline() { switchMode?(.inline) }
    @objc private func menuLocate() { locate?() }
    @objc private func menuSettings() { settings?() }
    @objc private func menuQuit() { quit?() }

    /// Convert CoreGraphics top-left screen coordinates to AppKit bottom-left coordinates.
    private static func cgToAppKit(_ cgRect: CGRect) -> CGRect {
        let primaryHeight = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.height
            ?? NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: cgRect.origin.x,
                      y: primaryHeight - cgRect.origin.y - cgRect.height,
                      width: cgRect.width,
                      height: cgRect.height)
    }

    func arrowScreenFrame(preferScreen: NSScreen? = nil) -> (NSScreen, CGRect)? {
        if let button = handle.button, let window = button.window {
            let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
            if frame.width > 0, frame.width < 120, frame.height > 0 {
                let center = NSPoint(x: frame.midX, y: frame.midY)
                if let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }),
                   abs(frame.maxY - screen.frame.maxY) < 12 {
                    if preferScreen == nil || preferScreen == screen {
                        return (screen, frame)
                    }
                }
            }
        }
        var cgRect = CGRect.zero
        if FBExtraItemFrame(ProcessInfo.processInfo.processIdentifier, &cgRect) {
            let appKitFrame = Self.cgToAppKit(cgRect)
            let center = NSPoint(x: appKitFrame.midX, y: appKitFrame.midY)
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
                if preferScreen == nil || preferScreen == screen {
                    return (screen, appKitFrame)
                }
            }
        }
        return nil
    }

    func isPossiblyClipped() -> Bool {
        if let (screen, frame) = arrowScreenFrame() {
            if let aux = screen.auxiliaryTopRightArea, frame.minX < aux.minX + 2 {
                return true
            }
            return false
        }
        // Only assert clipped if AX is trusted and we still couldn't find any visible on-screen frame.
        return FBTrusted()
    }

    func anchor(click: Bool) -> (NSScreen, CGFloat)? {
        let mouse = NSEvent.mouseLocation
        let position = click ? (lastClick ?? mouse) : mouse
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(position) }) ?? NSScreen.main else { return nil }

        if let (foundScreen, frame) = arrowScreenFrame(preferScreen: screen) {
            if !click || abs(position.x - frame.midX) <= 44 {
                return (foundScreen, frame.midX)
            }
        }
        if let lastClick, screen.frame.contains(lastClick) { return (screen, lastClick.x) }
        if let (foundScreen, frame) = arrowScreenFrame() {
            return (foundScreen, frame.midX)
        }
        return (screen, screen.frame.maxX - min(280, screen.frame.width / 4))
    }

    @discardableResult
    func locateAndPulse() -> Bool {
        pulseTask?.cancel()
        beaconPanel?.orderOut(nil)
        beaconPanel = nil

        let found = arrowScreenFrame()
        if let (screen, frame) = found {
            let barHeight = max(screen.safeAreaInsets.top, NSStatusBar.system.thickness)
            let host = NSHostingView(rootView: BeaconView())
            let size = host.fittingSize
            let x = min(max(screen.frame.minX + 10, (frame.midX - size.width / 2).rounded()),
                        screen.frame.maxX - size.width - 10)
            let rect = NSRect(x: x, y: screen.frame.maxY - barHeight - size.height - 2,
                              width: size.width, height: size.height)
            let panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.level = .popUpMenu
            panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
            panel.contentView = host
            panel.setFrame(rect, display: true)
            panel.orderFrontRegardless()
            beaconPanel = panel
        }

        pulseTask = Task { @MainActor [weak self] in
            for i in 0..<8 {
                guard !Task.isCancelled, let self else { break }
                self.handle.button?.highlight(i % 2 == 0)
                try? await Task.sleep(for: .milliseconds(360))
            }
            self?.handle.button?.highlight(false)
            try? await Task.sleep(for: .milliseconds(800))
            self?.beaconPanel?.orderOut(nil)
            self?.beaconPanel = nil
        }

        return found != nil
    }

    func update(_ state: Presentation, mode: LayoutMode, style: ArrowStyle = .badge, hiddenCount: Int = 0) {
        let label = "PP FoldBar · " + state.action
        let showCount = style == .badge && state != .arranging && hiddenCount > 0

        let symbolName: String
        switch style {
        case .circle:
            symbolName = state == .expanded && mode == .drawer ? "chevron.down.circle.fill" :
                (state.isOpen ? "chevron.right.circle.fill" : "chevron.left.circle.fill")
        case .badge, .minimal:
            symbolName = state == .expanded && mode == .drawer ? "chevron.down" :
                (state.isOpen ? "chevron.right" : "chevron.left")
        }

        let pointSize: CGFloat = style == .circle ? 15.5 : 13.5
        let weight: NSFont.Weight = style == .circle ? .medium : .bold
        let baseSymbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: label)
        let configured = baseSymbol?.withSymbolConfiguration(.init(pointSize: pointSize, weight: weight)) ?? baseSymbol

        let countText = showCount ? "\(hiddenCount)" : ""
        let font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        let textAttrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.black
        ]
        let textSize = showCount ? (countText as NSString).size(withAttributes: textAttrs) : .zero

        // Lock a constant status-item width per style so toggling collapsed/expanded never shifts menu bar icons.
        let width: CGFloat
        switch style {
        case .badge:
            width = hiddenCount >= 10 ? 40 : 34
        case .circle:
            width = 24
        case .minimal:
            width = 22
        }
        let height: CGFloat = 18

        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { box in
            if showCount {
                let symSize = configured?.size ?? NSSize(width: 9, height: 13)
                let gap: CGFloat = 2.5
                let totalW = symSize.width + gap + textSize.width
                let startX = ((box.width - totalW) / 2).rounded()
                if let configured {
                    NSColor.black.set()
                    configured.draw(at: NSPoint(x: startX, y: ((box.height - symSize.height) / 2).rounded()),
                                    from: .zero, operation: .sourceOver, fraction: 1)
                }
                let textY = ((box.height - textSize.height) / 2).rounded()
                (countText as NSString).draw(at: NSPoint(x: startX + symSize.width + gap, y: textY),
                                             withAttributes: textAttrs)
            } else if let configured {
                let symSize = configured.size
                NSColor.black.set()
                configured.draw(at: NSPoint(x: ((box.width - symSize.width) / 2).rounded(),
                                            y: ((box.height - symSize.height) / 2).rounded()),
                                from: .zero, operation: .sourceOver, fraction: 1)
            }
            return true
        }
        image.isTemplate = true
        if handle.length != width { handle.length = width }
        handle.button?.image = image
        handle.button?.setAccessibilityLabel(label)
        handle.button?.toolTip = label + "  ·  右键切换模式/设置  ·  ⌘ 拖动位置  ·  ⌥ 整理"
    }

    func remove() {
        pulseTask?.cancel()
        beaconPanel?.orderOut(nil)
        beaconPanel = nil
        NSStatusBar.system.removeStatusItem(handle)
    }
}
