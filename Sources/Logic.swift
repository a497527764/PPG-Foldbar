import Foundation

enum LayoutMode: String, CaseIterable, Identifiable {
    case drawer, inline
    var id: String { rawValue }
    var title: String {
        switch self {
        case .drawer: "下方浮栏"
        case .inline: "原位展开"
        }
    }
}

enum ArrowStyle: String, CaseIterable, Identifiable {
    case badge, minimal, circle
    var id: String { rawValue }
    var title: String {
        switch self {
        case .badge: "箭头 + 数量"
        case .minimal: "极简箭头"
        case .circle: "圆框箭头"
        }
    }
}

enum AppFilter: String, CaseIterable, Identifiable {
    case menuBar, other
    var id: String { rawValue }
}

enum ThemeMode: String, CaseIterable, Identifiable {
    case light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .light: "白色"
        case .dark: "黑色"
        }
    }
    var icon: String {
        switch self {
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        }
    }
}

enum BarSource: Int, Comparable {
    case liveAX = 0
    case systemHistory = 1
    case other = 2
    static func < (lhs: BarSource, rhs: BarSource) -> Bool { lhs.rawValue < rhs.rawValue }
    var isMenuBarApp: Bool { self != .other }
    var badge: String? {
        switch self {
        case .liveAX: "菜单栏"
        case .systemHistory: "已识别"
        case .other: nil
        }
    }
}

enum Visibility {
    static var owner: String { Bundle.main.bundleIdentifier ?? "local.pp.FoldBar" }
    static func selectable(_ id: String) -> Bool {
        !id.isEmpty && id != owner && !id.hasPrefix("com.apple.")
    }
    static func isHelperNoise(bundleID: String, bundlePath: String) -> Bool {
        if bundlePath.contains(".app/") { return true }
        if bundlePath.contains("/Input Methods/") { return true }
        let lower = bundleID.lowercased()
        if lower.hasSuffix(".helper") || lower.hasSuffix(".renderer") ||
            lower.hasSuffix(".agent") || lower.hasSuffix(".updater") ||
            lower.hasSuffix(".findersync") || lower.hasSuffix(".extension") {
            return true
        }
        return false
    }
    static func allow(running: Set<String>, hidden: [String], state: Presentation,
                      mode: LayoutMode, revealing: String?,
                      forceInline: Bool = false) -> [String]? {
        if state == .arranging || (state == .expanded && (mode == .inline || forceInline)) { return nil }
        var denied = running.intersection(hidden.filter { selectable($0) })
        if state == .revealed, let revealing { denied.remove(revealing) }
        guard !denied.isEmpty else { return nil }
        return running.subtracting(denied).union([
            owner,
            "com.apple.controlcenter",
            "com.apple.MenuBarAgent",
            "com.apple.systemuiserver",
            "com.apple.notificationcenterui",
            "com.apple.TextInputMenuAgent",
            "com.apple.campo"
        ]).sorted()
    }
}

struct DrawerLayout {
    let frame: CGRect
    let tip: CGFloat
    let itemWidth: CGFloat
    let actionStripWidth: CGFloat
    init(screen: CGRect, barHeight: CGFloat, anchor: CGFloat, count: Int,
         showLabels: Bool = false, showActions: Bool = false) {
        let cellW: CGFloat = showLabels ? 60 : 42
        let extraW: CGFloat = showActions ? 66 : 0
        let height: CGFloat = showLabels ? 78 : 62
        itemWidth = cellW
        actionStripWidth = extraW
        let contentW = 18 + CGFloat(count) * cellW + extraW
        let width = min(max(80, screen.width - 16), max(62, contentW))
        let x = min(max(screen.minX + 8, (anchor - width / 2).rounded()), screen.maxX - width - 8)
        frame = CGRect(x: x, y: screen.maxY - barHeight - (height + 1), width: width, height: height)
        tip = min(width - 22, max(22, anchor - x))
    }
}

enum Presentation: Equatable {
    case collapsed, expanded, arranging, revealed
    var isOpen: Bool { self != .collapsed }
    var label: String {
        switch self {
        case .collapsed: "已收起"
        case .expanded: "已展开"
        case .arranging: "整理中"
        case .revealed: "临时显示"
        }
    }
    var action: String {
        switch self {
        case .collapsed: "展开图标"
        case .expanded, .revealed: "收起图标"
        case .arranging: "完成整理"
        }
    }
    var toggled: Self { isOpen ? .collapsed : .expanded }
}

/// A separate deterministic clock for pointer behaviour. Entering the bar or
/// dragging resets the entire countdown, including when a display wakes up.
struct PointerClock {
    private var hoverSince: TimeInterval?
    private var awaySince: TimeInterval?
    private var needsExit = false

    mutating func reset(requireExit: Bool = false) {
        hoverSince = nil
        awaySince = nil
        needsExit = requireExit
    }

    mutating func sample(now: TimeInterval, state: Presentation, delay: Int,
                         hover: Bool, inBar: Bool, inHotArea: Bool,
                         busy: Bool) -> Presentation? {
        if !inHotArea { needsExit = false }
        guard !busy, state != .arranging else {
            hoverSince = nil
            awaySince = nil
            return nil
        }
        if state == .collapsed {
            awaySince = nil
            guard hover && inHotArea && !needsExit else {
                hoverSince = nil
                return nil
            }
            let start = hoverSince ?? now
            hoverSince = start
            if now - start >= 0.5 { return .expanded }
        } else {
            hoverSince = nil
            guard !inBar && delay > 0 else {
                awaySince = nil
                return nil
            }
            let start = awaySince ?? now
            awaySince = start
            if now - start >= Double(delay) { return .collapsed }
        }
        return nil
    }
}

enum Shortcut: Int, CaseIterable, Identifiable {
    case controlOptionB, controlOptionM, controlOptionCommandB, controlOptionSpace, off
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .controlOptionB: "⌃ ⌥ B"
        case .controlOptionM: "⌃ ⌥ M"
        case .controlOptionCommandB: "⌃ ⌥ ⌘ B"
        case .controlOptionSpace: "⌃ ⌥ 空格"
        case .off: "关闭"
        }
    }
}
