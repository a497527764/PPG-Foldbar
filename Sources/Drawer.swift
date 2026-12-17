import SwiftUI
import AppKit

struct BarApp: Identifiable {
    let id: String
    let name: String
    let icon: NSImage
    let pid: Int32
    let source: BarSource
    let outsideApplications: Bool
}

private struct Callout: Shape {
    let tip: CGFloat
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: 16, y: 8))
        p.addLine(to: CGPoint(x: tip - 10, y: 8))
        p.addCurve(to: CGPoint(x: tip, y: 1), control1: CGPoint(x: tip - 5, y: 8), control2: CGPoint(x: tip - 3, y: 1))
        p.addCurve(to: CGPoint(x: tip + 10, y: 8), control1: CGPoint(x: tip + 3, y: 1), control2: CGPoint(x: tip + 5, y: 8))
        p.addLine(to: CGPoint(x: w - 16, y: 8))
        p.addQuadCurve(to: CGPoint(x: w, y: 24), control: CGPoint(x: w, y: 8))
        p.addLine(to: CGPoint(x: w, y: h - 16))
        p.addQuadCurve(to: CGPoint(x: w - 16, y: h), control: CGPoint(x: w, y: h))
        p.addLine(to: CGPoint(x: 16, y: h))
        p.addQuadCurve(to: CGPoint(x: 0, y: h - 16), control: CGPoint(x: 0, y: h))
        p.addLine(to: CGPoint(x: 0, y: 24))
        p.addQuadCurve(to: CGPoint(x: 16, y: 8), control: CGPoint(x: 0, y: 8))
        p.closeSubpath()
        return p
    }
}

private struct DrawerView: View {
    let apps: [BarApp]
    let layout: DrawerLayout
    let showLabels: Bool
    let choose: (BarApp) -> Void
    let expandInline: () -> Void
    let openSettings: () -> Void
    @State private var hovered: String?

    private var row: some View {
        HStack(spacing: 0) {
            ForEach(apps) { app in
                Button { choose(app) } label: {
                    VStack(spacing: 3) {
                        Image(nsImage: app.icon).resizable().scaledToFit()
                            .frame(width: showLabels ? 28 : 29, height: showLabels ? 28 : 29)
                        if showLabels {
                            Text(app.name)
                                .font(.system(size: 10, weight: .medium))
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .foregroundStyle(.primary.opacity(0.86))
                                .frame(maxWidth: 52)
                        }
                    }
                    .frame(width: layout.itemWidth - 4, height: showLabels ? 54 : 38)
                    .background(Color.primary.opacity(hovered == app.id ? 0.12 : 0),
                                in: RoundedRectangle(cornerRadius: 10))
                    .frame(width: layout.itemWidth, height: showLabels ? 58 : 42)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { inside in hovered = inside ? app.id : nil }
                .help(app.name + "（点击临时显示到菜单栏）")
                .accessibilityLabel(app.name)
            }
        }
    }

    private var actionStrip: some View {
        HStack(spacing: 2) {
            Divider().frame(height: showLabels ? 34 : 24).opacity(0.45).padding(.horizontal, 4)
            Button { expandInline() } label: {
                Image(systemName: "menubar.arrow.up.rectangle")
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 26, height: 28)
                    .background(Color.primary.opacity(hovered == "__inline" ? 0.12 : 0),
                                in: RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.plain)
            .onHover { inside in hovered = inside ? "__inline" : nil }
            .help("临时全部原位展开到系统菜单栏")

            Button { openSettings() } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 26, height: 28)
                    .background(Color.primary.opacity(hovered == "__settings" ? 0.12 : 0),
                                in: RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.plain)
            .onHover { inside in hovered = inside ? "__settings" : nil }
            .help("打开 PP FoldBar 设置")
        }
        .foregroundStyle(.secondary)
    }

    var body: some View {
        HStack(spacing: 0) {
            let maxIconsWidth = layout.frame.width - 18 - layout.actionStripWidth
            if CGFloat(apps.count) * layout.itemWidth > maxIconsWidth {
                ScrollView(.horizontal, showsIndicators: false) { row }
                    .frame(width: max(42, maxIconsWidth), height: showLabels ? 62 : 46)
            } else {
                row
            }
            actionStrip
        }
        .padding(.horizontal, 9).padding(.top, 8)
        .frame(width: layout.frame.width, height: layout.frame.height)
        .background(.regularMaterial, in: Callout(tip: layout.tip))
        .overlay(Callout(tip: layout.tip).stroke(.primary.opacity(0.14), lineWidth: 1))
    }
}

private final class DrawerHost: NSHostingView<DrawerView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class Drawer {
    private var panel: NSPanel?
    private var global: Any?
    private var local: Any?
    private var clickAnchor: NSPoint?
    var dismiss: (() -> Void)?
    var choose: ((BarApp) -> Void)?
    var expandInline: (() -> Void)?
    var openSettings: (() -> Void)?

    func holds(_ point: NSPoint) -> Bool {
        panel?.frame.insetBy(dx: -5, dy: -8).contains(point) ?? false
    }

    func hide() {
        if let global { NSEvent.removeMonitor(global) }
        if let local { NSEvent.removeMonitor(local) }
        global = nil
        local = nil
        panel?.orderOut(nil)
        panel = nil
    }

    func show(_ apps: [BarApp], screen: NSScreen, x: CGFloat, showLabels: Bool = true, theme: ThemeMode = .dark) {
        hide()
        let height = max(screen.safeAreaInsets.top, NSStatusBar.system.thickness)
        let layout = DrawerLayout(screen: screen.frame, barHeight: height, anchor: x,
                                  count: apps.count, showLabels: showLabels, showActions: true)
        clickAnchor = NSPoint(x: x, y: screen.frame.maxY - height / 2)
        let view = DrawerView(
            apps: apps,
            layout: layout,
            showLabels: showLabels,
            choose: { [weak self] app in self?.choose?(app) },
            expandInline: { [weak self] in self?.expandInline?() },
            openSettings: { [weak self] in self?.openSettings?() }
        )
        let window = NSPanel(contentRect: layout.frame, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: theme == .dark ? .darkAqua : .aqua)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hidesOnDeactivate = false
        window.hasShadow = true
        window.level = .popUpMenu
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        window.acceptsMouseMovedEvents = true
        window.contentView = DrawerHost(rootView: view)
        window.setFrame(layout.frame, display: true)
        window.orderFrontRegardless()
        panel = window
        global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
            [weak self] _ in MainActor.assumeIsolated { self?.outside() }
        }
        local = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            if event.type == .keyDown {
                if event.keyCode == 53 {
                    MainActor.assumeIsolated { self?.dismiss?() }
                    return nil
                }
            } else {
                MainActor.assumeIsolated { self?.outside() }
            }
            return event
        }
    }

    private func outside() {
        let point = NSEvent.mouseLocation
        if let anchor = clickAnchor, abs(point.x - anchor.x) < 22, abs(point.y - anchor.y) < 19 { return }
        if panel?.frame.contains(point) == false { dismiss?() }
    }
}
