import SwiftUI
import ServiceManagement

private struct ThemePalette {
    let isDark: Bool

    var sidebar: Color { isDark ? Color(hex: 0x111113) : Color(hex: 0xF3F3F5) }
    var canvas: Color { isDark ? Color(hex: 0x161619) : Color(hex: 0xFAFAFB) }
    var surface: Color { isDark ? Color(hex: 0x1E1E22) : Color(hex: 0xFFFFFF) }
    var surfaceMuted: Color { isDark ? Color(hex: 0x26262B) : Color(hex: 0xECECEF) }
    var navActive: Color { isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.065) }
    var border: Color { isDark ? Color.white.opacity(0.09) : Color(hex: 0xE5E5E9) }
    var divider: Color { isDark ? Color.white.opacity(0.065) : Color(hex: 0xECECF0) }
    var textPrimary: Color { isDark ? Color(hex: 0xF5F5F7) : Color(hex: 0x111113) }
    var textSecondary: Color { isDark ? Color(hex: 0x9898A2) : Color(hex: 0x6B6B73) }
    var textTertiary: Color { isDark ? Color(hex: 0x66666F) : Color(hex: 0x9898A1) }
    var accentBg: Color { isDark ? Color(hex: 0xF5F5F7) : Color(hex: 0x141416) }
    var accentFg: Color { isDark ? Color(hex: 0x111113) : Color(hex: 0xFFFFFF) }
    var foldedRowBg: Color { isDark ? Color.white.opacity(0.04) : Color.black.opacity(0.025) }
    var switchOff: Color { isDark ? Color(hex: 0x3A3A42) : Color(hex: 0xD4D4D9) }
    var warningBg: Color { isDark ? Color.orange.opacity(0.13) : Color.orange.opacity(0.09) }
    var dangerBg: Color { isDark ? Color.red.opacity(0.15) : Color.red.opacity(0.08) }
}

private enum NavSection: Hashable {
    case menuBar
    case other
    case preferences
}

struct Settings: View {
    @ObservedObject var model: Model
    @State private var section: NavSection = .menuBar
    @State private var query = ""

    private var palette: ThemePalette { ThemePalette(isDark: model.theme == .dark) }

    private var currentPool: [BarApp] {
        section == .menuBar ? model.menuBarApps : model.otherApps
    }

    private var visibleApps: [BarApp] {
        currentPool.filter {
            query.isEmpty ||
            $0.name.localizedCaseInsensitiveContains(query) ||
            $0.id.localizedCaseInsensitiveContains(query)
        }
    }

    private var statusSummary: String {
        switch model.state {
        case .arranging: return "整理模式"
        case .collapsed: return model.active.isEmpty ? "当前未折叠" : "已折叠 \(model.active.count) 个图标"
        case .expanded: return model.mode == .drawer ? "浮栏已展开" : "已原位展开"
        case .revealed: return "临时显示中"
        }
    }

    // MARK: - Left Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Brand block (generous top space for window traffic light)
            VStack(alignment: .leading, spacing: 6) {
                Text("PP FoldBar")
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.textPrimary)
                Text(statusSummary)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.textSecondary)
            }
            .padding(.top, 42)
            .padding(.horizontal, 22)
            .padding(.bottom, 28)

            // Navigation items
            VStack(alignment: .leading, spacing: 6) {
                sidebarGroupLabel("图标分组")
                navItem(.menuBar, icon: "menubar.rectangle", title: "菜单栏应用", count: model.menuBarApps.count)
                navItem(.other, icon: "square.grid.2x2", title: "其他应用", count: model.otherApps.count)

                Spacer().frame(height: 18)

                sidebarGroupLabel("通用")
                navItem(.preferences, icon: "slider.horizontal.3", title: "偏好设置", count: nil)
            }
            .padding(.horizontal, 14)

            Spacer()

            // Bottom theme switcher & quit
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 3) {
                    ForEach(ThemeMode.allCases) { item in
                        let active = model.theme == item
                        Button { model.theme = item } label: {
                            HStack(spacing: 5) {
                                Image(systemName: item.icon)
                                    .font(.system(size: 11, weight: .semibold))
                                Text(item.title)
                                    .font(.system(size: 12, weight: active ? .semibold : .medium))
                            }
                            .foregroundStyle(active ? palette.accentFg : palette.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background(active ? palette.accentBg : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                    }
                }
                .padding(3)
                .background(palette.surfaceMuted, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(palette.border, lineWidth: 0.7))

                HStack {
                    Text("v1.4 · 本机运行")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.textTertiary)
                    Spacer()
                    Button("退出") { NSApp.terminate(nil) }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.textSecondary)
                        .help("退出并恢复系统原有的菜单栏布局")
                }
                .padding(.horizontal, 2)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 22)
        }
        .frame(width: 224)
        .frame(maxHeight: .infinity)
        .background(palette.sidebar)
        .overlay(alignment: .trailing) {
            Rectangle().fill(palette.divider).frame(width: 1)
        }
    }

    private func sidebarGroupLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(palette.textTertiary)
            .padding(.horizontal, 10)
            .padding(.bottom, 4)
    }

    private func navItem(_ target: NavSection, icon: String, title: String, count: Int?) -> some View {
        let active = section == target
        return Button {
            section = target
            query = ""
            if target != .preferences { model.scan() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: active ? .semibold : .regular))
                    .frame(width: 18)
                    .foregroundStyle(active ? palette.textPrimary : palette.textSecondary)
                Text(title)
                    .font(.system(size: 13.5, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? palette.textPrimary : palette.textSecondary)
                Spacer()
                if let count {
                    Text("\(count)")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(active ? palette.textPrimary : palette.textTertiary)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(active ? palette.navActive : Color.clear, in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    // MARK: - Right Main Canvas

    private var mainArea: some View {
        VStack(alignment: .leading, spacing: 0) {
            pageHeader
                .padding(.horizontal, 34)
                .padding(.top, 34)
                .padding(.bottom, 22)

            Divider().overlay(palette.divider)

            VStack(alignment: .leading, spacing: 18) {
                banners

                if section == .preferences {
                    preferencesContent
                } else {
                    appListContent
                }
            }
            .padding(.horizontal, 34)
            .padding(.top, 24)
            .padding(.bottom, 26)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas)
    }

    private var pageTitle: String {
        switch section {
        case .menuBar: "菜单栏应用"
        case .other: "其他运行中应用"
        case .preferences: "偏好设置"
        }
    }

    private var pageSubtitle: String {
        switch section {
        case .menuBar: "睁眼保持常驻显示，闭眼折叠收纳进箭头"
        case .other: "后台运行或当前未探测到菜单栏图标的应用"
        case .preferences: "自定义展开方式、箭头外观与自动收起节奏"
        }
    }

    private var pageHeader: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text(pageTitle)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(palette.textPrimary)
                Text(pageSubtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(palette.textSecondary)
            }

            Spacer(minLength: 20)

            HStack(spacing: 12) {
                Button { model.locateArrow() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "scope").font(.system(size: 12, weight: .medium))
                        Text("找箭头").font(.system(size: 12.5, weight: .medium))
                    }
                    .foregroundStyle(palette.textPrimary)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(palette.surface, in: Capsule())
                    .overlay(Capsule().strokeBorder(palette.border, lineWidth: 0.9))
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help("在菜单栏高亮定位箭头位置")

                Button { model.toggle() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: model.state == .arranging ? "checkmark" :
                                (model.state.isOpen ? "chevron.right" : "chevron.left"))
                            .font(.system(size: 11.5, weight: .bold))
                        Text(model.state.action)
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    .foregroundStyle(palette.accentFg)
                    .padding(.horizontal, 16)
                    .frame(height: 32)
                    .background(palette.accentBg, in: Capsule())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
        }
    }

    // MARK: - Alerts / Notices

    @ViewBuilder
    private var banners: some View {
        if !model.isInstalledInSystemApplications || model.problem != nil ||
            model.locateNotice != nil || model.arrowClipped || (!model.trusted && section != .preferences) {
            VStack(spacing: 10) {
                if !model.isInstalledInSystemApplications {
                    alertCard(icon: "folder.badge.exclamationmark", tint: .red, bg: palette.dangerBg,
                              text: "macOS 27 要求 PP FoldBar 放在 /Applications 目录中运行，否则收起图标时自身箭头会被系统一并隐藏。")
                }
                if let problem = model.problem {
                    alertCard(icon: "exclamationmark.triangle.fill", tint: .orange, bg: palette.warningBg, text: problem)
                }
                if let notice = model.locateNotice {
                    alertCard(icon: "scope", tint: palette.textPrimary, bg: palette.surfaceMuted, text: notice)
                } else if model.arrowClipped {
                    HStack(spacing: 12) {
                        Image(systemName: "eye.slash.fill").font(.system(size: 13)).foregroundStyle(.orange)
                        Text("箭头可能被刘海或「«」溢出区遮挡，请按住 ⌘ 将箭头拖到菜单栏靠右位置。")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Button("找箭头") { model.locateArrow() }
                            .buttonStyle(MonoOutlineButton(palette: palette))
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(palette.warningBg, in: RoundedRectangle(cornerRadius: 12))
                }
                if !model.trusted && section != .preferences {
                    HStack(spacing: 12) {
                        Image(systemName: "hand.raised.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(palette.textPrimary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("建议授予「辅助功能」权限")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(palette.textPrimary)
                            Text("开启后可实时精准探测当前菜单栏图标，并支持浮栏直接打开应用菜单。")
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.textSecondary)
                        }
                        Spacer(minLength: 8)
                        Button("前往授权") { model.requestAccessibility() }
                            .buttonStyle(MonoOutlineButton(palette: palette))
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(palette.border, lineWidth: 0.8))
                }
            }
        }
    }

    private func alertCard(icon: String, tint: Color, bg: Color, text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 13)).foregroundStyle(tint)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(bg, in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - App List View

    private var appListContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Airy toolbar: compact search on left, spaced text controls on right
            HStack(spacing: 16) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.textTertiary)
                    TextField("搜索应用名称…", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundStyle(palette.textPrimary)
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(palette.textTertiary)
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                    }
                }
                .padding(.horizontal, 12)
                .frame(width: 248, height: 34)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(palette.border, lineWidth: 0.8))

                Spacer()

                HStack(spacing: 16) {
                    if section == .menuBar {
                        Button("全部折叠") { model.chooseAllMenuBar() }
                            .buttonStyle(MonoQuietButton(palette: palette))
                            .disabled(model.menuBarApps.isEmpty)
                    }
                    if !model.chosen.isEmpty {
                        Button("全部显示") { model.clearChosen() }
                            .buttonStyle(MonoQuietButton(palette: palette))
                    }
                    Button { model.scan() } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.clockwise").font(.system(size: 11.5, weight: .medium))
                            Text("刷新")
                        }
                    }
                    .buttonStyle(MonoQuietButton(palette: palette))
                }
            }

            // Spacious App List Card
            ScrollView {
                LazyVStack(spacing: 0) {
                    if query.isEmpty && section == .menuBar {
                        ForEach(model.chosen, id: \.self) { id in
                            if !model.apps.contains(where: { $0.id == id }) {
                                HStack(spacing: 12) {
                                    Text(id)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(palette.textSecondary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("未运行")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(palette.textTertiary)
                                    Button("移除") { model.choose(id) }
                                        .buttonStyle(MonoQuietButton(palette: palette))
                                }
                                .padding(.horizontal, 18)
                                .frame(height: 44)
                                Divider().overlay(palette.divider).padding(.leading, 18)
                            }
                        }
                    }

                    ForEach(Array(visibleApps.enumerated()), id: \.element.id) { idx, app in
                        appRow(app)
                        if idx < visibleApps.count - 1 {
                            Divider().overlay(palette.divider).padding(.leading, 62)
                        }
                    }

                    if visibleApps.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "tray")
                                .font(.system(size: 22))
                                .foregroundStyle(palette.textTertiary)
                            Text(section == .menuBar ? "当前未检测到菜单栏应用" : "没有匹配的其他运行中应用")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 64)
                    }
                }
            }
            .frame(maxHeight: .infinity)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(palette.border, lineWidth: 0.8))

            // Quiet footer hint
            HStack(spacing: 16) {
                HStack(spacing: 5) {
                    Image(systemName: "eye").font(.system(size: 11))
                    Text("常驻菜单栏")
                }
                HStack(spacing: 5) {
                    Image(systemName: "eye.slash.fill").font(.system(size: 11))
                    Text("已折叠收纳")
                }
                Spacer()
                Text("按住 ⌘ 可拖动菜单栏箭头位置")
            }
            .font(.system(size: 11.5))
            .foregroundStyle(palette.textTertiary)
            .padding(.horizontal, 4)
        }
    }

    private func appRow(_ app: BarApp) -> some View {
        let index = model.chosen.firstIndex(of: app.id)
        let isFolded = index != nil

        return HStack(spacing: 14) {
            Button { model.choose(app.id) } label: {
                HStack(spacing: 14) {
                    Image(nsImage: app.icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 28, height: 28)
                        .opacity(isFolded ? 0.48 : 1)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(app.name)
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(isFolded ? palette.textSecondary : palette.textPrimary)
                                .lineLimit(1)

                            if app.outsideApplications {
                                Text("外置路径")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(palette.warningBg, in: Capsule())
                                    .help("该应用不在 /Applications 中，macOS 27 收起图标时会将其一并隐藏；移入 /Applications 即可常驻。")
                            }
                        }
                    }

                    Spacer(minLength: 12)
                }
                .frame(height: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if let index {
                HStack(spacing: 6) {
                    Text("#\(index + 1)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.textSecondary)
                        .frame(minWidth: 24)

                    HStack(spacing: 2) {
                        Button { model.moveChosen(app.id, offset: -1) } label: {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(palette.textSecondary)
                                .frame(width: 22, height: 24)
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .disabled(index == 0)
                        .opacity(index == 0 ? 0.22 : 0.85)
                        .help("上移浮栏顺序")

                        Button { model.moveChosen(app.id, offset: 1) } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(palette.textSecondary)
                                .frame(width: 22, height: 24)
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .disabled(index == model.chosen.count - 1)
                        .opacity(index == model.chosen.count - 1 ? 0.22 : 0.85)
                        .help("下移浮栏顺序")
                    }
                }
                .padding(.trailing, 4)
            }

            Button { model.choose(app.id) } label: {
                Image(systemName: isFolded ? "eye.slash.fill" : "eye")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isFolded ? palette.accentFg : palette.textSecondary)
                    .frame(width: 38, height: 28)
                    .background(isFolded ? palette.accentBg : palette.surfaceMuted,
                                in: RoundedRectangle(cornerRadius: 8))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .help(isFolded ? "已折叠收纳 · 点击睁眼恢复菜单栏常驻" : "菜单栏常驻显示 · 点击闭眼折叠收纳")
        }
        .padding(.horizontal, 18)
        .background(isFolded ? palette.foldedRowBg : Color.clear)
        .help(app.id)
    }

    // MARK: - Preferences View

    private var preferencesContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                prefGroup("展开与外观") {
                    settingRow("点按箭头时", "右键菜单栏箭头也可随时切换展开方式") {
                        monoSegment(selection: $model.mode, options: [
                            (LayoutMode.drawer, "下方浮栏"),
                            (LayoutMode.inline, "原位展开")
                        ])
                    }
                    rowDivider
                    settingRow("箭头样式", "所有样式均锁定等宽，展开不引发图标位移") {
                        monoSegment(selection: $model.arrowStyle, options: ArrowStyle.allCases.map { ($0, $0.title) })
                    }
                    if model.mode == .drawer {
                        rowDivider
                        settingRow("浮栏显示应用名称", "在下方浮栏图标下方附带简洁应用名") {
                            Toggle("浮栏显示应用名称", isOn: $model.showDrawerLabels)
                        }
                        rowDivider
                        settingRow("浮栏直接打开菜单",
                                   model.direct ? (model.trusted ? "仅在应用有单个原生菜单时尝试直接打开" : "需在系统辅助功能中允许 PP FoldBar") :
                                   "点浮栏图标时临时在菜单栏显示对应图标") {
                            Toggle("浮栏直接打开菜单", isOn: $model.direct)
                        }
                    }
                }

                prefGroup("自动收起与快捷键") {
                    settingRow("自动收起", "鼠标离开菜单栏与浮栏后开始倒计时") {
                        Picker("自动收起", selection: $model.delay) {
                            ForEach(Model.delays, id: \.self) { n in
                                Text(n == 0 ? "从不" : "\(n) 秒后").tag(n)
                            }
                        }
                        .frame(width: 124)
                    }
                    rowDivider
                    settingRow("悬停展开", "指针停留在菜单栏右半侧半秒后自动展开") {
                        Toggle("悬停展开", isOn: $model.hover)
                    }
                    rowDivider
                    settingRow("全局快捷键", model.keyError ? "快捷键注册失败，请换一组组合键" : "随时一键展开或收起收纳图标") {
                        Picker("全局快捷键", selection: $model.shortcut) {
                            ForEach(Shortcut.allCases) { key in Text(key.title).tag(key) }
                        }
                        .frame(width: 124)
                    }
                }

                prefGroup("启动与系统") {
                    settingRow("启动时自动收起", "打开 PP FoldBar 后自动折叠已收纳图标") {
                        Toggle("启动时自动收起", isOn: $model.collapseAtStart)
                    }
                    rowDivider
                    settingRow("登录时启动", "开机进入桌面后自动在后台运行") {
                        HStack(spacing: 10) {
                            if model.loginApproval {
                                Button("前往批准") { SMAppService.openSystemSettingsLoginItems() }
                                    .buttonStyle(MonoOutlineButton(palette: palette))
                            }
                            Toggle("登录时启动", isOn: Binding(get: { model.login }, set: model.setLogin))
                        }
                    }
                }

                if let error = model.loginError {
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            .padding(.bottom, 8)
        }
    }

    private func prefGroup<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.textTertiary)
                .padding(.leading, 4)
            VStack(spacing: 0) { content() }
                .padding(.horizontal, 20)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(palette.border, lineWidth: 0.8))
        }
    }

    private func settingRow<C: View>(_ title: String, _ note: String? = nil,
                                     @ViewBuilder content: () -> C) -> some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(palette.textPrimary)
                if let note {
                    Text(note)
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.textSecondary)
                }
            }
            Spacer(minLength: 16)
            content().labelsHidden().accessibilityLabel(title)
        }
        .frame(minHeight: note == nil ? 52 : 60)
    }

    private var rowDivider: some View {
        Divider().overlay(palette.divider)
    }

    private func monoSegment<T: Hashable>(selection: Binding<T>, options: [(T, String)]) -> some View {
        HStack(spacing: 3) {
            ForEach(options, id: \.0) { value, label in
                let active = selection.wrappedValue == value
                Button { selection.wrappedValue = value } label: {
                    Text(label)
                        .font(.system(size: 12, weight: active ? .semibold : .medium))
                        .foregroundStyle(active ? palette.accentFg : palette.textSecondary)
                        .padding(.horizontal, 12)
                        .frame(height: 26)
                        .background(active ? palette.accentBg : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
        }
        .padding(3)
        .background(palette.surfaceMuted, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(palette.border, lineWidth: 0.7))
    }

    // MARK: - Body (840 × 620 — 1.5x spacious width with generous breathing room)

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            mainArea
        }
        .toggleStyle(MonoSwitch(palette: palette))
        .preferredColorScheme(model.theme == .dark ? .dark : .light)
        .frame(width: 840, height: 620)
        .background(palette.canvas.ignoresSafeArea())
        .onChange(of: model.state) { _, next in
            if next == .arranging { section = .menuBar }
        }
        .task(id: model.trusted) {
            guard !model.trusted else { return }
            while !Task.isCancelled && !model.trusted {
                try? await Task.sleep(for: .seconds(1))
                if FBTrusted() {
                    model.scan()
                    break
                }
            }
        }
    }
}

// MARK: - Minimalist Monochrome Controls

private struct MonoSwitch: ToggleStyle {
    let palette: ThemePalette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule()
                .fill(configuration.isOn ? palette.accentBg : palette.switchOff)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle()
                        .fill(configuration.isOn ? palette.accentFg : Color.white)
                        .shadow(color: .black.opacity(0.18), radius: 1, y: 0.8)
                        .padding(2.5)
                }
                .frame(width: 38, height: 22)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: configuration.isOn)
                .frame(width: 42, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}

private struct MonoQuietButton: ButtonStyle {
    let palette: ThemePalette
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(configuration.isPressed ? palette.textPrimary : palette.textSecondary)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(configuration.isPressed ? palette.surfaceMuted : Color.clear,
                        in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
            .focusEffectDisabled()
    }
}

private struct MonoOutlineButton: ButtonStyle {
    let palette: ThemePalette
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(palette.textPrimary)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(configuration.isPressed ? palette.surfaceMuted : palette.surface,
                        in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(palette.border, lineWidth: 0.8))
            .contentShape(Rectangle())
            .focusEffectDisabled()
    }
}
