import SwiftUI

@MainActor
struct HubPopoverView: View {
    @ObservedObject var state: ToolHubState
    let openTool: (Tool) -> Void
    let runAction: (ToolCommand, Tool) -> Void
    let quit: () -> Void
    var requestPermissions: () -> Void = {}
    var layoutChanged: () -> Void = {}
    @State private var managingLoginItems = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if managingLoginItems {
                LoginItemsView(state: state) { managingLoginItems = false }
            } else {
                header
                if state.permissions.current != nil || !state.missingPermissions.isEmpty {
                    permissionRow
                }
                VStack(spacing: 4) {
                    ForEach(Tool.allCases) { tool in card(tool) }
                }
            }
            if let error = state.errorMessage {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .help(error)
            }
            if !managingLoginItems {
                Divider()
                footer
            }
        }
        .padding(10)
        .frame(width: 328)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear(perform: layoutChanged)
        .onChange(of: managingLoginItems) { _, _ in layoutChanged() }
        .onChange(of: state.missingPermissions.isEmpty) { _, _ in layoutChanged() }
        .onChange(of: state.permissions.current) { _, _ in layoutChanged() }
        .onChange(of: state.loginItems.values.contains(.approval)) { _, _ in layoutChanged() }
        .onChange(of: state.errorMessage) { _, _ in layoutChanged() }
    }

    private var permissionRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "hand.raised.fill").foregroundStyle(.orange)
            if let current = state.permissions.current {
                Text("等待 \(current.name) 授权").lineLimit(1)
                Spacer(minLength: 0)
                if state.permissions.remaining.count > 1 {
                    Button("跳过", action: state.skipPermission)
                }
                Button("停止", action: state.stopPermissions)
            } else {
                Text("\(state.missingPermissions.count) 个应用需要授权")
                Spacer(minLength: 0)
                Button(state.missingPermissions.count > 1 ? "依次申请" : "申请授权", action: requestPermissions)
                    .buttonStyle(.borderedProminent)
                    .help(state.missingPermissions.map(\.name).joined(separator: "、"))
            }
        }
        .font(.system(size: 11, weight: .medium))
        .controlSize(.small)
        .padding(.horizontal, 8)
        .frame(height: 32)
        .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "square.grid.2x2.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.tint)
            Text("ToolHub").font(.system(size: 13, weight: .bold))
            Text("\(state.running.count)/\(Tool.allCases.count) 运行")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .foregroundStyle(.tint)
                .background(Color.accentColor.opacity(0.13), in: Capsule())
            Spacer(minLength: 0)
            if state.running.count < Tool.allCases.count {
                Button("启动全部", action: state.launchAll).controlSize(.mini)
            }
            iconButton("arrow.clockwise", label: "刷新状态") {
                state.refresh()
                state.refreshLoginItems()
            }
            iconButton("arrow.down.circle", label: "检查更新…") { MacUpdater.shared.check() }
            iconButton("power", label: "退出 ToolHub", action: quit)
        }
        .padding(.horizontal, 2)
    }

    private func card(_ tool: Tool) -> some View {
        let running = state.running.contains(tool)
        let tint = color(for: tool)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Button { openTool(tool) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: tool.symbol)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(tint)
                            .frame(width: 28, height: 28)
                            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(tool.name).font(.system(size: 11, weight: .semibold))
                                Circle()
                                    .fill(running ? Color.green : Color.secondary.opacity(0.4))
                                    .frame(width: 5, height: 5)
                                    .accessibilityLabel("运行中")
                                    .accessibilityHidden(!running)
                            }
                            Text(running ? summary(for: tool) : "未运行")
                                .font(.system(size: 10))
                                .monospacedDigit()
                                .foregroundStyle(summaryColor(for: tool))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 1)
                    }
                    .padding(.vertical, 5)
                    .padding(.leading, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(help(for: tool))
                if state.permissionGranted(tool) == false && state.permissions.current == nil {
                    Button("授权") { runAction(.requestPermission, tool) }
                        .controlSize(.small)
                        .help("请求 \(tool.name) 的系统权限")
                }
                HStack(spacing: 2) { quickActions(for: tool) }
                Button { openTool(tool) } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("打开 \(tool.name)")
            }
        }
        .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.primary.opacity(0.06)))
    }

    private var footer: some View {
        HStack {
            Toggle("合并子工具图标", isOn: Binding(get: { state.merged }, set: { state.setMerged($0) }))
            Spacer(minLength: 8)
            Button { managingLoginItems = true } label: {
                HStack(spacing: 5) {
                    Text("开机自启")
                    Text(state.loginItems.count == LoginItem.all.count
                         ? "\(state.loginCount)/\(LoginItem.all.count)" : "…")
                        .monospacedDigit()
                        .foregroundStyle(.tint)
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 6)
                .frame(height: 24)
                .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("管理各应用的开机自启")
        }
        .font(.system(size: 10))
        .toggleStyle(.switch)
        .controlSize(.mini)
        .padding(.horizontal, 2)
    }

    private func color(for tool: Tool) -> Color {
        switch tool {
        case .smoothdisplay: .indigo
        case .quicksnip: .teal
        case .swiftmos: .cyan
        case .swiftlogi: .purple
        case .swiftglint: .orange
        }
    }

    private func permissionHint(for tool: Tool) -> String? {
        switch tool {
        case .quicksnip where state.snip?.hasPermission == false: "需屏幕录制权限"
        case .swiftlogi where state.logi?.needsInputMonitoring == true: "需输入监控权限"
        case .swiftmos where state.mos?.hasPermission == false: "需辅助功能权限"
        case .swiftglint where state.glint?.hudEnabled == true && state.glint?.hasPermission == false:
            "候选翻译需辅助功能权限"
        default: nil
        }
    }

    private func summaryColor(for tool: Tool) -> Color {
        if permissionHint(for: tool) != nil { return .orange }
        guard tool == .swiftlogi, let battery = state.logi?.lowestBattery,
              (1...20).contains(battery) else { return .secondary }
        return battery <= 10 ? .red : .orange
    }

    private func summary(for tool: Tool) -> String {
        if let hint = permissionHint(for: tool) { return hint }
        switch tool {
        case .smoothdisplay:
            guard let display = state.display else { return "正在读取显示器" }
            guard !display.resolution.isEmpty else { return "未检测到显示器" }
            var parts = [display.resolution, display.isHiDPI ? "HiDPI" : "LoDPI"]
            if display.refreshRate > 0 { parts.append("\(display.refreshRate) Hz") }
            if display.virtualCount > 0 { parts.append("\(display.virtualCount) 虚拟") }
            return parts.joined(separator: " · ")
        case .quicksnip:
            guard let snip = state.snip else { return "正在读取快捷键" }
            return "截图 \(snip.captureHotKey) · 贴图 \(snip.pinHotKey) · \(snip.pinCount) 张"
        case .swiftmos:
            guard let mos = state.mos else { return "正在读取滚动设置" }
            if mos.legacyConflict { return "检测到原版 Mos · 已暂停" }
            return "平滑\(mos.smooth ? "开" : "关") · 反转\(mos.reverse ? "开" : "关") · 步长 \(mos.step)"
        case .swiftlogi:
            guard let logi = state.logi else { return "正在读取罗技设备" }
            guard logi.deviceCount > 0 else { return logi.summary }
            return "\(logi.summary) · \(logi.onlineCount)/\(logi.deviceCount) 在线"
        case .swiftglint:
            guard let glint = state.glint else { return "正在读取词典状态" }
            if !glint.dictReady { return "词典未就绪" }
            let hud = glint.hudEnabled ? "浮窗开" : "浮窗关"
            let permission = glint.hasPermission ? "候选词就绪" : "仅查词"
            let speech = glint.autoSpeech ? " · 自动朗读" : ""
            return "\(hud) · \(permission)\(speech)"
        }
    }

    private func help(for tool: Tool) -> String {
        if let hint = permissionHint(for: tool) { return "\(hint)，点击打开 \(tool.name) 处理" }
        switch tool {
        case .smoothdisplay:
            return state.display?.name ?? tool.name
        case .swiftmos:
            guard let mos = state.mos else { break }
            let inertia = "惯性 \(String(format: "%.1f", mos.duration))"
            if mos.hasPermission, !mos.tapActive, mos.smooth || mos.reverse {
                return "\(inertia) · 滚动监听已暂停"
            }
            return inertia
        case .swiftlogi:
            guard let logi = state.logi else { break }
            let devices = summary(for: tool)
            return logi.legacyConflict ? "\(devices) · 检测到 OpenLogi" : devices
        case .swiftglint:
            guard let glint = state.glint else { break }
            var details: [String] = []
            if !glint.lastQuery.isEmpty { details.append("上次查询 \(glint.lastQuery)") }
            if glint.legacyConflict { details.append("检测到原版 Glint") }
            if !details.isEmpty { return details.joined(separator: " · ") }
        default:
            break
        }
        return "打开 \(tool.name)"
    }

    @ViewBuilder
    private func quickActions(for tool: Tool) -> some View {
        switch tool {
        case .smoothdisplay:
            iconButton("arrow.clockwise", label: "刷新显示器列表") { runAction(.refresh, tool) }
        case .quicksnip:
            iconButton("viewfinder", label: "截图") { runAction(.capture, tool) }
            iconButton("pin", label: "贴图") { runAction(.pinClipboard, tool) }
            iconButton("gearshape", label: "QuickSnip 设置") { runAction(.openSettings, tool) }
        case .swiftmos:
            iconButton("waveform", label: state.mos?.smooth == true ? "关闭平滑滚动" : "开启平滑滚动",
                       tint: state.mos?.smooth == true ? .cyan : .secondary) { runAction(.toggleSmooth, tool) }
            iconButton("arrow.up.arrow.down", label: state.mos?.reverse == true ? "关闭反转滚动" : "开启反转滚动",
                       tint: state.mos?.reverse == true ? .cyan : .secondary) { runAction(.toggleReverse, tool) }
        case .swiftlogi:
            iconButton("arrow.clockwise", label: "刷新罗技设备") { runAction(.refresh, tool) }
        case .swiftglint:
            iconButton("doc.on.clipboard", label: "查询剪贴板") { runAction(.lookupClipboard, tool) }
            iconButton("text.bubble", label: state.glint?.hudEnabled == true ? "关闭浮窗" : "开启浮窗",
                       tint: state.glint?.hudEnabled == true ? .orange : .secondary) { runAction(.toggleHUD, tool) }
        }
    }

    private func iconButton(_ symbol: String, label: String, tint: Color? = nil,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(tint ?? .primary)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(label)
        .accessibilityLabel(label)
    }
}
