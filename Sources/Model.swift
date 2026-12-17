import AppKit
import SwiftUI
import ServiceManagement

@MainActor
final class Model: ObservableObject {
    static let delays = [0, 1, 3, 5, 10, 15, 30, 60]
    private let prefs: UserDefaults
    private var bar: MenuBar?
    private var key: HotKey?
    private var timer: Timer?
    private var clock = PointerClock()
    private var suspended = false
    private var observation: NSKeyValueObservation?
    private var refresh: Task<Void, Never>?
    private var press: Task<Void, Never>?
    private var locateTask: Task<Void, Never>?
    private let drawer = Drawer()
    private var settings: (() -> Void)?
    private var running: Set<String> = []
    private var confirmedMenuBarIDs: Set<String> = []
    private var lastReleasedAt: TimeInterval = 0
    private var lastAllowed: [String]?
    private var revealing: String?
    private var forceInline = false
    private var stoppedForError = false

    @Published private(set) var apps: [BarApp] = []
    @Published private(set) var chosen: [String]
    @Published private(set) var state: Presentation = .arranging
    @Published private(set) var trusted = false
    @Published private(set) var problem: String?
    @Published private(set) var locateNotice: String?
    @Published private(set) var arrowClipped = false
    @Published private(set) var keyError = false
    @Published private(set) var login = false
    @Published private(set) var loginApproval = false
    @Published private(set) var loginError: String?

    @Published var theme: ThemeMode {
        didSet {
            prefs.set(theme.rawValue, forKey: "theme")
            onThemeChanged?(theme)
        }
    }
    var onThemeChanged: ((ThemeMode) -> Void)?

    @Published var mode: LayoutMode {
        didSet {
            prefs.set(mode.rawValue, forKey: "mode")
            forceInline = false
            if state.isOpen && state != .arranging { select(.collapsed) }
            else { updateBarVisual() }
        }
    }
    @Published var arrowStyle: ArrowStyle {
        didSet {
            prefs.set(arrowStyle.rawValue, forKey: "arrowStyle")
            updateBarVisual()
        }
    }
    @Published var showDrawerLabels: Bool {
        didSet { prefs.set(showDrawerLabels, forKey: "showDrawerLabels") }
    }
    @Published var direct: Bool {
        didSet {
            prefs.set(direct, forKey: "direct")
            if direct && !FBTrusted() { FBRequestAccess() }
            trusted = FBTrusted()
        }
    }
    @Published var delay: Int {
        didSet { prefs.set(delay, forKey: "delay"); updateTimer() }
    }
    @Published var hover: Bool {
        didSet { prefs.set(hover, forKey: "hover"); updateTimer() }
    }
    @Published var shortcut: Shortcut {
        didSet { prefs.set(shortcut.rawValue, forKey: "shortcut"); bindKey() }
    }
    @Published var collapseAtStart: Bool {
        didSet { prefs.set(collapseAtStart, forKey: "collapseAtStart") }
    }

    init(defaults: UserDefaults = .standard) {
        prefs = defaults
        defaults.register(defaults: [
            "delay": 10,
            "collapseAtStart": true,
            "showDrawerLabels": true,
            "arrowStyle": ArrowStyle.badge.rawValue
        ])
        let savedDelay = defaults.integer(forKey: "delay")
        delay = Self.delays.contains(savedDelay) ? savedDelay : 10
        hover = defaults.bool(forKey: "hover")
        let defaultTheme: ThemeMode = NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .dark : .light
        theme = ThemeMode(rawValue: defaults.string(forKey: "theme") ?? "") ?? defaultTheme
        mode = LayoutMode(rawValue: defaults.string(forKey: "mode") ?? "") ?? .drawer
        arrowStyle = ArrowStyle(rawValue: defaults.string(forKey: "arrowStyle") ?? "") ?? .badge
        showDrawerLabels = defaults.bool(forKey: "showDrawerLabels")
        direct = defaults.bool(forKey: "direct")
        chosen = (defaults.stringArray(forKey: "chosen") ?? []).filter { Visibility.selectable($0) }
        confirmedMenuBarIDs = Set(defaults.stringArray(forKey: "confirmedMenuBarIDs") ?? [])
        shortcut = Shortcut(rawValue: defaults.integer(forKey: "shortcut")) ?? .controlOptionB
        collapseAtStart = defaults.bool(forKey: "collapseAtStart")
        if defaults.bool(forKey: "completedSetupV2") {
            state = collapseAtStart ? .collapsed : .expanded
        }
    }

    var active: [BarApp] {
        chosen.compactMap { id in apps.first { $0.id == id } }
    }

    /// Pool 1: Apps that genuinely have a menu bar icon. Completely independent of `chosen` (folded state).
    var menuBarApps: [BarApp] {
        apps.filter { $0.source.isMenuBarApp }
    }

    /// Pool 2: Other running apps without a detected menu bar icon. Strictly disjoint from `menuBarApps`.
    var otherApps: [BarApp] {
        apps.filter { !$0.source.isMenuBarApp }
    }

    var isInstalledInSystemApplications: Bool {
        Bundle.main.bundlePath.hasPrefix("/Applications/")
    }

    func start(settings: @escaping () -> Void) {
        self.settings = settings
        let bar = MenuBar()
        bar.clickedHandle = { [weak self] in self?.toggle(click: true) }
        bar.arrange = { [weak self] in self?.arrange() }
        bar.settings = { [weak self] in
            if self?.state == .expanded && self?.mode == .drawer { self?.select(.collapsed) }
            settings()
        }
        bar.switchMode = { [weak self] nextMode in
            self?.mode = nextMode
        }
        bar.locate = { [weak self] in self?.locateArrow() }
        bar.quit = { NSApp.terminate(nil) }
        bar.stateProvider = { [weak self] in
            guard let self else { return (.collapsed, .drawer, 0) }
            return (self.state, self.mode, self.active.count)
        }
        self.bar = bar

        drawer.dismiss = { [weak self] in self?.select(.collapsed) }
        drawer.choose = { [weak self] app in self?.reveal(app) }
        drawer.expandInline = { [weak self] in self?.expandInlineOnce() }
        drawer.openSettings = { [weak self] in
            self?.select(.collapsed)
            settings()
        }

        let key = HotKey()
        key.action = { [weak self] in self?.toggle() }
        self.key = key
        bindKey()
        refreshLogin()
        observation = NSWorkspace.shared.observe(\.runningApplications, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.scheduleRefresh() }
        }
        scan()
        guard FBAvailable() else { failed(); return }
        if active.isEmpty && state == .expanded { state = .collapsed }
        render()
        updateTimer()
        scheduleVisibilityCheck()
    }

    private func scheduleRefresh() {
        refresh?.cancel()
        refresh = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            guard let self, self.bar != nil else { return }
            let before = self.active.map(\.pid)
            self.scan()
            if self.state == .expanded && self.mode == .drawer && before != self.active.map(\.pid) {
                self.select(.collapsed)
            } else {
                self.updateBarVisual()
                self.apply()
            }
        }
    }

    private static func knownMenuBarEntries() -> (ids: Set<String>, names: Set<String>) {
        var ids = Set<String>()
        var names = Set<String>()
        func ingest(_ positions: [String: Any]?) {
            guard let positions else { return }
            for key in positions.keys where key.hasPrefix("status:") {
                let rest = key.dropFirst("status:".count)
                if let range = rest.range(of: "::") {
                    let ident = String(rest[..<range.lowerBound])
                    if !ident.isEmpty {
                        ids.insert(ident)
                        names.insert(ident.lowercased())
                    }
                }
            }
        }
        // Read via cfprefsd first (works without Full Disk Access)
        ingest(UserDefaults(suiteName: "com.apple.MenuBarAgent")?.dictionary(forKey: "TrailingItemPreferredPositions"))
        // Also try direct plist paths when accessible
        let paths = [
            NSHomeDirectory() + "/Library/Group Containers/com.apple.MenuBar/Library/Preferences/com.apple.MenuBar.plist",
            NSHomeDirectory() + "/Library/Preferences/com.apple.MenuBarAgent.plist"
        ]
        for path in paths {
            if let dict = NSDictionary(contentsOfFile: path) as? [String: Any] {
                ingest(dict["TrailingItemPreferredPositions"] as? [String: Any])
            }
        }
        return (ids, names)
    }

    func scan() {
        trusted = FBTrusted()
        let known = Self.knownMenuBarEntries()
        let all = NSWorkspace.shared.runningApplications.filter { !$0.isTerminated }
        running = Set(all.compactMap(\.bundleIdentifier))
        var seen = Set<String>()
        var items: [BarApp] = []
        for app in all {
            guard let id = app.bundleIdentifier, Visibility.selectable(id),
                  let url = app.bundleURL, url.pathExtension.lowercased() == "app",
                  seen.insert(id).inserted else { continue }
            let axCount = trusted ? Int(FBExtraItemCount(app.processIdentifier)) : 0
            let isNoise = Visibility.isHelperNoise(bundleID: id, bundlePath: url.path)
            if isNoise && axCount == 0 && !chosen.contains(id) { continue }
            let name = app.localizedName ?? id
            let stem = url.deletingPathExtension().lastPathComponent.lowercased()
            let execName = (Bundle(url: url)?.executableURL?.lastPathComponent ?? "").lowercased()
            let inHistory = known.ids.contains(id) ||
                known.names.contains(name.lowercased()) ||
                known.names.contains(stem) ||
                (!execName.isEmpty && known.names.contains(execName))
            // Top-level .accessory (LSUIElement) apps are menu-bar tray apps (catches Qt apps like PixPin even without AX/FDA).
            let isAccessoryTray = app.activationPolicy == .accessory && !isNoise
            let isRestrictedNow = state != .arranging && !(state == .expanded && (mode == .inline || forceInline))
            let recentlyReleased = ProcessInfo.processInfo.systemUptime - lastReleasedAt < 1.5
            let keepConfirmed = isRestrictedNow || recentlyReleased
            let wasConfirmed = keepConfirmed && confirmedMenuBarIDs.contains(id)
            if axCount > 0 {
                confirmedMenuBarIDs.insert(id)
            } else if !keepConfirmed && trusted && !isAccessoryTray {
                // Only drop a previously confirmed regular app when menu bar is unrestricted, settled, and AX confirms no icon.
                confirmedMenuBarIDs.remove(id)
            }
            let source: BarSource
            if axCount > 0 || wasConfirmed {
                source = .liveAX
            } else if isAccessoryTray || (!trusted && inHistory) {
                // When AX is trusted: trust live AX + accessory tray apps (zero regular-app false positives).
                // When AX is NOT trusted yet: include MenuBarAgent history so regular apps like WeChat/FlClash/Antigravity still appear.
                source = .systemHistory
            } else {
                source = .other
            }
            let outsideApps = !url.path.hasPrefix("/Applications/") && !url.path.hasPrefix("/System/")
            items.append(BarApp(id: id, name: name,
                                icon: app.icon ?? NSWorkspace.shared.icon(forFile: url.path),
                                pid: app.processIdentifier,
                                source: source,
                                outsideApplications: outsideApps))
        }
        prefs.set(Array(confirmedMenuBarIDs).sorted(), forKey: "confirmedMenuBarIDs")
        apps = items.sorted {
            if $0.source != $1.source { return $0.source < $1.source }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        checkArrowVisibility()
    }

    func choose(_ id: String) {
        guard Visibility.selectable(id) else { return }
        if chosen.contains(id) { chosen.removeAll { $0 == id } }
        else { chosen.append(id) }
        prefs.set(chosen, forKey: "chosen")
        updateBarVisual()
        if state != .arranging { select(.collapsed) }
    }

    func chooseAllMenuBar() {
        for app in menuBarApps where !chosen.contains(app.id) {
            chosen.append(app.id)
        }
        prefs.set(chosen, forKey: "chosen")
        updateBarVisual()
        if state != .arranging { select(.collapsed) }
    }

    func clearChosen() {
        chosen.removeAll()
        prefs.set(chosen, forKey: "chosen")
        updateBarVisual()
        if state != .arranging { select(.collapsed) }
    }

    func moveChosen(_ id: String, offset: Int) {
        guard let index = chosen.firstIndex(of: id) else { return }
        let target = index + offset
        guard target >= 0 && target < chosen.count else { return }
        chosen.swapAt(index, target)
        prefs.set(chosen, forKey: "chosen")
    }

    func requestAccessibility() {
        FBRequestAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        trusted = FBTrusted()
    }

    func locateArrow() {
        locateTask?.cancel()
        locateNotice = nil
        guard let bar else { return }
        let shown = bar.locateAndPulse()
        arrowClipped = bar.isPossiblyClipped()
        if shown {
            locateNotice = "已在菜单栏箭头下方高亮提示 · 按住 ⌘ 可拖动箭头到靠右位置"
        } else {
            locateNotice = "当前未检测到屏幕上的箭头（可能被刘海或「«」溢出区遮挡）。请先点「完成整理」收起几个图标，再按住 ⌘ 将箭头拖到菜单栏靠右位置。"
        }
        locateTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            self?.locateNotice = nil
        }
    }

    private func scheduleVisibilityCheck() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            self?.checkArrowVisibility()
        }
    }

    func checkArrowVisibility() {
        guard let bar else { return }
        arrowClipped = bar.isPossiblyClipped()
    }

    func stop() {
        observation?.invalidate()
        refresh?.cancel()
        press?.cancel()
        locateTask?.cancel()
        timer?.invalidate()
        timer = nil
        drawer.hide()
        FBRelease()
        bar?.remove()
        bar = nil
        key?.stop()
        key = nil
    }

    func refreshLogin() {
        trusted = FBTrusted()
        let status = SMAppService.mainApp.status
        login = status == .enabled || status == .requiresApproval
        loginApproval = status == .requiresApproval
        checkArrowVisibility()
    }

    func setLogin(_ enable: Bool) {
        loginError = nil
        do {
            if enable {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            loginError = "登录项未更改。请将 PP FoldBar 放入「应用程序」后重试。\n" + error.localizedDescription
        }
        refreshLogin()
    }

    private func bindKey() { keyError = !(key?.bind(shortcut) ?? true) }

    func closeSettings() {
        if state == .arranging && !stoppedForError { select(.collapsed) }
    }

    func toggle(click: Bool = false) {
        if state == .collapsed && (active.isEmpty || stoppedForError) { arrange(); return }
        select(state.toggled, click: click)
    }

    func arrange() {
        if state == .arranging { if stoppedForError { settings?() } else { select(.collapsed) }; return }
        // Release visibility restriction FIRST so hidden menu bar icons return before scanning.
        select(.arranging)
        scan()
        settings?()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard let self, self.state == .arranging else { return }
            self.scan()
        }
    }

    func expandInlineOnce() {
        forceInline = true
        select(.expanded)
    }

    private func select(_ next: Presentation, click: Bool = false) {
        press?.cancel()
        if next != .revealed { revealing = nil }
        if next != .expanded { forceInline = false }
        if state == .arranging && next != .arranging {
            prefs.set(true, forKey: "completedSetupV2")
            stoppedForError = false
            problem = nil
        }
        state = next
        render(click: click)
        updateTimer(requireExit: next == .collapsed)
        scheduleVisibilityCheck()
    }

    private func updateBarVisual() {
        let effectiveMode: LayoutMode = forceInline ? .inline : mode
        bar?.update(state, mode: effectiveMode, style: arrowStyle, hiddenCount: active.count)
    }

    private func render(click: Bool = false) {
        guard let bar, !suspended else { return }
        drawer.hide()
        let effectiveMode: LayoutMode = forceInline ? .inline : mode
        if state == .expanded && effectiveMode == .drawer {
            if let (screen, x) = bar.anchor(click: click), !active.isEmpty {
                drawer.show(active, screen: screen, x: x, showLabels: showDrawerLabels, theme: theme)
            } else { state = .collapsed }
        }
        updateBarVisual()
        apply()
    }

    private func apply() {
        guard !suspended, !stoppedForError, bar != nil else { return }
        let ids = Visibility.allow(running: running, hidden: chosen, state: state,
                                   mode: mode, revealing: revealing, forceInline: forceInline)
        guard ids != lastAllowed else { return }
        lastAllowed = ids
        guard let ids else {
            lastReleasedAt = ProcessInfo.processInfo.systemUptime
            FBRelease()
            return
        }
        FBApply(ids) { [weak self] success in
            MainActor.assumeIsolated {
                if !success { self?.failed() }
            }
        }
    }

    private func failed() {
        FBRelease()
        lastAllowed = nil
        stoppedForError = true
        press?.cancel()
        state = .arranging
        forceInline = false
        drawer.hide()
        updateBarVisual()
        updateTimer()
        problem = "系统未能启用按应用收纳，已停止隐藏。点「完成整理」重试。"
        settings?()
    }

    private func reveal(_ app: BarApp) {
        revealing = app.id
        select(.revealed)
        guard direct, FBTrusted(), !stoppedForError else { return }
        let pid = app.pid
        press = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            guard self?.state == .revealed, self?.revealing == app.id,
                  NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == app.id else { return }
            // A press may time out after actually opening a menu. Never send it twice.
            _ = await Task.detached(priority: .userInitiated) { FBPressSingleExtra(pid) }.value
        }
    }

    func pause() {
        suspended = true
        press?.cancel()
        drawer.hide()
        if state != .arranging { state = .collapsed }
        forceInline = false
        lastAllowed = nil
        FBRelease()
        updateTimer()
    }

    func resume() {
        suspended = false
        scan()
        displaysChanged()
    }

    func displaysChanged() {
        guard bar != nil else { return }
        if state == .expanded && mode == .drawer || state == .revealed { select(.collapsed) }
        else { render(); updateTimer() }
    }

    private func updateTimer(requireExit: Bool = false) {
        timer?.invalidate()
        timer = nil
        clock.reset(requireExit: requireExit)
        guard bar != nil, !suspended, (state == .collapsed && hover) ||
                (state == .expanded && delay != 0) || state == .revealed else { return }
        let interval: Double = state == .collapsed ? 0.125 : 0.15
        let tick = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        tick.tolerance = interval * 0.2
        RunLoop.main.add(tick, forMode: .common)
        timer = tick
    }

    private func poll() {
        let mouse = NSEvent.mouseLocation
        var inBar = false
        var hot = false
        for screen in NSScreen.screens {
            let rect = screen.frame
            guard mouse.x >= rect.minX, mouse.x < rect.maxX,
                  mouse.y <= rect.maxY,
                  mouse.y >= rect.maxY - max(screen.safeAreaInsets.top, NSStatusBar.system.thickness)
            else { continue }
            inBar = true
            hot = mouse.x >= (screen.auxiliaryTopRightArea?.minX ?? rect.midX)
            break
        }
        let busy = NSEvent.pressedMouseButtons != 0 || NSEvent.modifierFlags.contains(.command)
        if state == .collapsed && (active.isEmpty || stoppedForError) { return }
        let countdown = state == .revealed ? (delay == 0 ? 15 : max(delay, 10)) : delay
        if let next = clock.sample(now: ProcessInfo.processInfo.systemUptime, state: state,
                                   delay: countdown, hover: hover, inBar: inBar || drawer.holds(mouse), inHotArea: hot,
                                   busy: busy) { select(next) }
    }
}
