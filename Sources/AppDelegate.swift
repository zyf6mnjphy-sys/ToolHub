import AppKit
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let state = ToolHubState()
    private let panel = MenuBarPanel()
    private let permissionGuide = PermissionGuide()
    private var permissionObserver: AnyCancellable?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let current = NSRunningApplication.current
        let earlierInstance = NSRunningApplication.runningApplications(withBundleIdentifier: ToolHubState.bundleID)
            .contains { app in
                guard !app.isTerminated, app.processIdentifier != current.processIdentifier else { return false }
                if let otherDate = app.launchDate, let currentDate = current.launchDate, otherDate != currentDate {
                    return otherDate < currentDate
                }
                return app.processIdentifier < current.processIdentifier
            }
        guard !earlierInstance else {
            NSApp.terminate(nil)
            return
        }

        NSApp.setActivationPolicy(.accessory)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        if let button = item.button {
            let image = NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: "ToolHub")
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageOnly
            button.toolTip = "ToolHub"
            button.target = self
            button.action = #selector(statusItemClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(returnToHub(_:)),
            name: Notification.Name("com.personal.toolhub.returnToHub"),
            object: nil, suspensionBehavior: .deliverImmediately
        )
        permissionObserver = state.$permissions.map(\.requested).removeDuplicates().sink { [weak self] tool in
            guard let self else { return }
            permissionGuide.update(for: tool, state: state)
        }
        state.start()
        MacUpdater.shared.start()
        if CommandLine.arguments.dropFirst().elementsEqual(["--request-permissions"]) {
            // Explicit onboarding only. A normal login never starts a prompt batch.
            state.requestPermissionsWhenReady()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard statusItem != nil else { return }
        DistributedNotificationCenter.default().removeObserver(self)
        panel.close()
        state.shutdown()
    }

    @objc private func statusItemClicked() {
        guard let button = statusItem?.button else { return }
        if NSApp.currentEvent?.type == .rightMouseUp {
            panel.close()
            showQuickMenu(from: button)
        } else if panel.isVisible {
            panel.close()
        } else {
            openHubPanel()
        }
    }

    @objc private nonisolated func returnToHub(_ notification: Notification) {
        Task { @MainActor [weak self] in self?.openHubPanel() }
    }

    private func openHubPanel() {
        guard let anchor = statusItem?.button?.window?.frame else { return }
        state.closeChildPanels()
        state.refresh()
        state.refreshLoginItems()
        let view = HubPopoverView(
            state: state,
            openTool: { [weak self] in self?.openTool($0) },
            runAction: { [weak self] in self?.runAction($0, for: $1) },
            quit: { NSApp.terminate(nil) },
            requestPermissions: { [weak self] in
                guard let self else { return }
                self.panel.close()
                self.state.beginPermissions(self.state.missingPermissions)
            }
        )
        panel.show(content: view, under: anchor)
    }

    private func openTool(_ tool: Tool) {
        runAction(.openPanel, for: tool)
    }

    private func runAction(_ action: ToolCommand, for tool: Tool) {
        if action == .requestPermission {
            panel.close()
            state.beginPermissions([tool])
            return
        }
        if action.opensAnchoredPanel {
            guard let anchor = statusItem?.button?.window?.frame else { return }
            panel.close()
            state.closeChildPanels(except: tool)
            state.perform(action, for: tool, anchor: anchor)
            return
        }

        switch action {
        case .capture, .pinClipboard, .openSettings:
            panel.close()
            state.closeChildPanels()
        default:
            break
        }
        state.perform(action, for: tool)
    }

    private func showQuickMenu(from button: NSStatusBarButton) {
        guard let statusItem else { return }
        state.refreshHubLoginItem()
        let menu = NSMenu()
        menu.autoenablesItems = false
        for tool in Tool.allCases {
            let item = addMenuItem(tool.name, action: #selector(openToolFromMenu(_:)), to: menu)
            item.representedObject = tool.rawValue
        }
        menu.addItem(.separator())
        addMenuItem("刷新状态", action: #selector(refreshStatus), to: menu)
        if state.running.count < Tool.allCases.count {
            addMenuItem("启动全部", action: #selector(launchAll), to: menu)
        }
        addMenuItem("合并子工具图标", action: #selector(toggleMerged), to: menu).state = state.merged ? .on : .off
        let login = addMenuItem("ToolHub 开机自启", action: #selector(toggleLaunchAtLogin), to: menu)
        login.state = state.launchAtLogin ? .on : .off
        menu.addItem(MacUpdater.shared.menuItem())
        login.isEnabled = !state.loginBusy && state.loginItems[.hub]?.canChange == true
        menu.addItem(.separator())
        addMenuItem("退出 ToolHub", action: #selector(quit), key: "q", to: menu)
        statusItem.menu = menu
        button.performClick(nil)
        statusItem.menu = nil
    }

    @discardableResult
    private func addMenuItem(_ title: String, action: Selector, key: String = "", to menu: NSMenu) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func openToolFromMenu(_ item: NSMenuItem) {
        if let name = item.representedObject as? String, let tool = Tool(rawValue: name) { openTool(tool) }
    }
    @objc private func refreshStatus() { state.refresh() }
    @objc private func launchAll() { state.launchAll() }
    @objc private func toggleMerged() { state.setMerged(!state.merged) }
    @objc private func toggleLaunchAtLogin() { state.setLaunchAtLogin(!state.launchAtLogin, for: .hub) }
    @objc private func quit() { NSApp.terminate(nil) }
}
