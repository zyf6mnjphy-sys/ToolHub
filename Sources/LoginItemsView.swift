import AppKit
import SwiftUI

@MainActor
struct LoginItemsView: View {
    @ObservedObject var state: ToolHubState
    let back: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Button(action: back) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("返回 ToolHub")
                .help("返回 ToolHub")
                Text("开机自启").font(.system(size: 13, weight: .bold))
                Spacer(minLength: 0)
                if state.loginBusy {
                    ProgressView().controlSize(.mini).accessibilityLabel("正在处理登录项")
                }
                Button("全部开启") { state.setAllLoginItems(true) }
                    .disabled(state.loginBusy || !state.loginItems.values.contains(.disabled))
                Button("全部关闭") { state.setAllLoginItems(false) }
                    .disabled(state.loginBusy || state.loginCount == 0)
            }
            .controlSize(.small)
            .frame(height: 24)

            VStack(spacing: 0) {
                ForEach(LoginItem.all) { item in
                    if item != .hub { Divider().padding(.leading, 37) }
                    LoginItemRow(item: item, status: state.loginItems[item], busy: state.loginBusy) {
                        state.setLaunchAtLogin($0, for: item)
                    }
                }
            }
            .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.06)))

            HStack(spacing: 5) {
                Image(systemName: "clock")
                Text("下次登录生效，当前运行的应用不受影响")
                Spacer(minLength: 0)
                Button(action: state.refreshLoginItems) {
                    Image(systemName: "arrow.clockwise")
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(state.loginBusy)
                .accessibilityLabel("刷新开机自启状态")
                .help("刷新开机自启状态")
            }
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .padding(.leading, 4)

            if state.loginItems.values.contains(.approval) {
                Label("请在系统设置的「通用 → 登录项」中允许待批准的应用。", systemImage: "exclamationmark.circle")
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }
}

@MainActor
private struct LoginItemRow: View {
    let item: LoginItem
    let status: LoginStatus?
    let busy: Bool
    let setEnabled: (Bool) -> Void
    @State private var icon: NSImage?

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if let icon {
                    Image(nsImage: icon).resizable()
                } else {
                    Image(systemName: "app.dashed").foregroundStyle(.secondary)
                }
            }
            .frame(width: 22, height: 22)
            .accessibilityHidden(true)
            .onAppear { icon = NSWorkspace.shared.icon(forFile: item.appURL.path) }
            Text(item.name)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
                .foregroundStyle(status?.canChange == false ? .secondary : .primary)
            Spacer(minLength: 0)
            switch status {
            case .approval:
                Text("待批准").foregroundStyle(.orange)
            case .unavailable(let reason):
                Text(reason).foregroundStyle(.secondary).lineLimit(1).help(reason)
            case nil:
                Text("读取中").foregroundStyle(.secondary)
            default:
                EmptyView()
            }
            Toggle("\(item.name) 开机自启", isOn: Binding(get: { status?.selected ?? false }, set: { setEnabled($0) }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .disabled(busy || status?.canChange != true)
                .accessibilityLabel("\(item.name) 开机自启")
        }
        .font(.system(size: 10))
        .frame(height: 29)
        .padding(.horizontal, 8)
    }
}
