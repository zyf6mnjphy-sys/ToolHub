import AppKit
import OSLog
import SwiftUI

enum Tool: String, CaseIterable, Identifiable, Sendable {
    case smoothdisplay, quicksnip, swiftmos, swiftlogi, swiftglint

    var id: String { rawValue }
    var name: String {
        switch self {
        case .smoothdisplay: "SmoothDisplay"
        case .quicksnip: "QuickSnip"
        case .swiftmos: "SwiftMos"
        case .swiftlogi: "SwiftLogi"
        case .swiftglint: "SwiftGlint"
        }
    }
    var bundleID: String {
        switch self {
        case .smoothdisplay: "com.local.SmoothDisplay"
        case .quicksnip: "com.quicksnip.app"
        case .swiftmos: "com.personal.swiftmos"
        case .swiftlogi: "com.personal.swiftlogi"
        case .swiftglint: "com.personal.swiftglint"
        }
    }
    var appURL: URL { URL(fileURLWithPath: "/Applications/\(name).app") }
    var symbol: String {
        switch self {
        case .smoothdisplay: "display"
        case .quicksnip: "scissors"
        case .swiftmos: "computermouse.fill"
        case .swiftlogi: "keyboard.fill"
        case .swiftglint: "character.book.closed.fill"
        }
    }
}

enum ToolCommand: String {
    case openPanel, closePanel, refresh
    case capture, pinClipboard, openSettings, toggleSmooth, toggleReverse, lookupClipboard, toggleHUD
    case requestPermission

    var opensAnchoredPanel: Bool { self == .openPanel || self == .lookupClipboard }
}

// Only an explicit grant (or the user's Skip action) advances a batch.
// Relaunching a child temporarily removes its status and must not advance it.
struct PermissionBatch {
    private(set) var remaining: [Tool] = []
    private(set) var requested: Tool?
    var current: Tool? { remaining.first }

    init(_ tools: [Tool] = []) {
        for tool in tools where !remaining.contains(tool) { remaining.append(tool) }
    }

    mutating func advance(allowed: Bool?) -> Tool? {
        guard let tool = current, let allowed else { return nil }
        if allowed { skip(); return nil }
        guard requested == nil else { return nil }
        requested = tool
        return tool
    }

    mutating func skip() {
        if !remaining.isEmpty { remaining.removeFirst() }
        requested = nil
    }
}

struct DisplaySummary {
    let name: String
    let resolution: String
    let refreshRate: Int
    let isHiDPI: Bool
    let displayCount: Int
    let virtualCount: Int
}

struct SnipSummary {
    let captureHotKey: String
    let pinHotKey: String
    let pinCount: Int
    let hasPermission: Bool
    let launchAtLogin: Bool
}

struct MosSummary {
    let smooth: Bool
    let reverse: Bool
    let hasPermission: Bool
    let tapActive: Bool
    let step: Int
    let duration: Double
    let legacyConflict: Bool
}

struct LogiSummary {
    let deviceCount: Int
    let onlineCount: Int
    let summary: String
    let lowestBattery: Int
    let needsInputMonitoring: Bool
    let legacyConflict: Bool
}

struct GlintSummary {
    let hudEnabled: Bool
    let hasPermission: Bool
    let dictReady: Bool
    let autoSpeech: Bool
    let lastQuery: String
    let legacyConflict: Bool
}

@MainActor
final class ToolHubState: NSObject, ObservableObject {
    static let bundleID = "com.personal.toolhub"

    @Published private(set) var running: Set<Tool> = []
    @Published private(set) var display: DisplaySummary?
    @Published private(set) var snip: SnipSummary?
    @Published private(set) var mos: MosSummary?
    @Published private(set) var logi: LogiSummary?
    @Published private(set) var glint: GlintSummary?
    @Published private(set) var merged = UserDefaults.standard.object(forKey: "mergeChildIcons") as? Bool ?? true
    private let loginAgent = HubLaunchAgent()
    @Published private(set) var loginItems: [LoginItem: LoginStatus] = [:]
    @Published private(set) var loginBusy = false
    @Published private(set) var permissions = PermissionBatch()
    private var permissionTask: Task<Void, Never>?
    var launchAtLogin: Bool { loginItems[.hub]?.selected ?? false }
    var loginCount: Int { loginItems.values.filter(\.selected).count }
    @Published private(set) var errorMessage: String?

    private let center = DistributedNotificationCenter.default()
    private let log = Logger(subsystem: ToolHubState.bundleID, category: "IPC")
    private let workspace = NSWorkspace.shared
    private let modeURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/ToolHub/hub_mode.json")
    private var runningPIDs: [Tool: pid_t] = [:]
    private var ready: Set<Tool> = []
    private var launching: Set<Tool> = []
    private var pending: [Tool: PendingCommand] = [:]
    private var timer: Timer?

    private struct PendingCommand {
        let id = UUID()
        let action: ToolCommand
        let anchor: NSRect?
    }

    private struct Mode: Encodable {
        let merged: Bool
        let pid = ProcessInfo.processInfo.processIdentifier
        let updatedAt = Date().timeIntervalSince1970
    }

    enum StatusUpdate: Sendable {
        case display(DisplaySummary)
        case snip(SnipSummary)
        case mos(MosSummary)
        case logi(LogiSummary)
        case glint(GlintSummary)

        init?(tool: Tool, info: [AnyHashable: Any]) {
            switch tool {
            case .smoothdisplay:
                guard let resolution = info["resolution"] as? String else { return nil }
                self = .display(DisplaySummary(
                    name: info["displayName"] as? String ?? "",
                    resolution: resolution,
                    refreshRate: info["refreshRate"] as? Int ?? 0,
                    isHiDPI: info["isHiDPI"] as? Bool ?? false,
                    displayCount: info["displayCount"] as? Int ?? 0,
                    virtualCount: info["virtualCount"] as? Int ?? 0
                ))
            case .quicksnip:
                guard let hotKey = info["captureHotKey"] as? String else { return nil }
                self = .snip(SnipSummary(
                    captureHotKey: hotKey,
                    pinHotKey: info["pinHotKey"] as? String ?? "",
                    pinCount: info["pinCount"] as? Int ?? 0,
                    hasPermission: info["hasPermission"] as? Bool ?? false,
                    launchAtLogin: info["launchAtLogin"] as? Bool ?? false
                ))
            case .swiftmos:
                guard let smooth = info["smooth"] as? Bool,
                      let reverse = info["reverse"] as? Bool,
                      let hasPermission = info["hasPermission"] as? Bool,
                      let tapActive = info["tapActive"] as? Bool,
                      let step = info["step"] as? Int,
                      let duration = info["duration"] as? Double,
                      let legacyConflict = info["legacyConflict"] as? Bool else { return nil }
                self = .mos(MosSummary(
                    smooth: smooth, reverse: reverse, hasPermission: hasPermission, tapActive: tapActive,
                    step: step, duration: duration, legacyConflict: legacyConflict
                ))
            case .swiftlogi:
                guard let deviceCount = info["deviceCount"] as? Int,
                      let onlineCount = info["onlineCount"] as? Int,
                      let summary = info["summary"] as? String,
                      let lowestBattery = info["lowestBattery"] as? Int,
                      let legacyConflict = info["legacyConflict"] as? Bool else { return nil }
                self = .logi(LogiSummary(
                    deviceCount: deviceCount, onlineCount: onlineCount, summary: summary,
                    lowestBattery: lowestBattery,
                    needsInputMonitoring: info["inputMonitoringRequired"] as? Bool == true
                        && info["inputMonitoring"] as? String != "granted",
                    legacyConflict: legacyConflict
                ))
            case .swiftglint:
                guard let hudEnabled = info["hudEnabled"] as? Bool,
                      let hasPermission = info["hasPermission"] as? Bool,
                      let dictReady = info["dictReady"] as? Bool,
                      let autoSpeech = info["autoSpeech"] as? Bool,
                      let lastQuery = info["lastQuery"] as? String,
                      let legacyConflict = info["legacyConflict"] as? Bool else { return nil }
                self = .glint(GlintSummary(
                    hudEnabled: hudEnabled, hasPermission: hasPermission, dictReady: dictReady,
                    autoSpeech: autoSpeech, lastQuery: lastQuery, legacyConflict: legacyConflict
                ))
            }
        }
    }

    func start() {
        center.addObserver(self, selector: #selector(statusReceived(_:)),
                           name: Notification.Name("com.personal.toolhub.statusUpdate"),
                           object: nil, suspensionBehavior: .deliverImmediately)
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            workspace.notificationCenter.addObserver(self, selector: #selector(workspaceChanged(_:)),
                                                     name: name, object: nil)
        }
        setMerged(merged)
        refresh()
        let timer = Timer(timeInterval: 3, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func shutdown() {
        stopPermissions()
        timer?.invalidate()
        timer = nil
        pending.removeAll()
        closeChildPanels()
        do { try writeMode(false) } catch { NSLog("ToolHub could not write standalone mode: %@", error.localizedDescription) }
        broadcastMode(false)
        center.removeObserver(self)
        workspace.notificationCenter.removeObserver(self)
    }

    func setMerged(_ value: Bool) {
        do {
            try writeMode(value)
            merged = value
            UserDefaults.standard.set(value, forKey: "mergeChildIcons")
            broadcastMode(value)
            errorMessage = nil
        } catch {
            errorMessage = "无法保存合并设置：\(error.localizedDescription)"
        }
    }

    private func writeMode(_ merged: Bool) throws {
        try FileManager.default.createDirectory(at: modeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(Mode(merged: merged))
        try data.write(to: modeURL, options: .atomic)
    }

    private func broadcastMode(_ merged: Bool) {
        center.postNotificationName(Notification.Name("com.personal.toolhub.setMergedMode"),
                                    object: nil, userInfo: ["merged": merged], deliverImmediately: true)
    }

    func permissionGranted(_ tool: Tool) -> Bool? {
        switch tool {
        case .swiftmos: mos?.hasPermission
        case .swiftglint: glint.map { !$0.hudEnabled || $0.hasPermission }
        case .quicksnip: snip?.hasPermission
        case .swiftlogi: logi.map { !$0.needsInputMonitoring }
        default: nil
        }
    }

    private static let protectedTools: [Tool] = [.swiftmos, .swiftglint, .swiftlogi, .quicksnip]
    var missingPermissions: [Tool] {
        Self.protectedTools.filter { permissionGranted($0) == false }
    }

    func requestPermissionsWhenReady() {
        guard permissions.current == nil else { return }
        permissionTask?.cancel()
        permissionTask = Task { [weak self] in
            // Ask running tools for live state. Allow slow starts and never
            // treat an unknown state as a denial.
            for attempt in 1...20 {
                do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
                guard let self else { return }
                reconcileRunningApps()
                let waiting = Self.protectedTools.contains { self.running.contains($0) && self.permissionGranted($0) == nil }
                if (!waiting && attempt >= 4) || attempt == 20 {
                    beginPermissions(missingPermissions)
                    return
                }
                if attempt.isMultiple(of: 4) { requestStatus() }
            }
        }
    }

    func beginPermissions(_ tools: [Tool]) {
        guard permissions.current == nil else { return }
        permissionTask?.cancel()
        permissions = PermissionBatch(tools.filter { permissionGranted($0) == false })
        guard permissions.current != nil else { return }
        closeChildPanels()
        permissionTask = Task { [weak self] in
            var last: Tool?
            var attempts = 0
            while !Task.isCancelled {
                // Allow the previous prompt or menu panel to finish closing.
                do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
                guard let self, let current = permissions.current else { return }
                if last != current { last = current; attempts = 0 }
                attempts += 1
                if attempts > 170 {
                    stopPermissions()
                    return
                }
                let allowed = permissionGranted(current)
                if let tool = permissions.advance(allowed: allowed) {
                    send(.requestPermission, to: tool)
                }
                if attempts % 3 == 0 { requestStatus() }
            }
        }
    }

    @objc func skipPermission() { permissions.skip() }
    @objc func stopPermissions() {
        permissionTask?.cancel()
        permissionTask = nil
        permissions = PermissionBatch()
    }

    func refreshLoginItems() { updateLoginItems(nil, items: []) }

    func refreshHubLoginItem() { loginItems[.hub] = loginAgent.read(.hub) }

    func setLaunchAtLogin(_ value: Bool, for item: LoginItem = .hub) {
        updateLoginItems(value, items: [item])
    }

    func setAllLoginItems(_ enabled: Bool) {
        let changes = LoginItem.all.filter {
            guard let status = loginItems[$0] else { return false }
            return status.canChange && status.selected != enabled
        }
        updateLoginItems(enabled, items: changes)
    }

    private func updateLoginItems(_ enabled: Bool?, items: [LoginItem]) {
        guard !loginBusy else { return }
        loginBusy = true
        if enabled != nil { errorMessage = nil }
        Task { [weak self, loginAgent] in
            let (statuses, errors) = await Task.detached(priority: .userInitiated) {
                let errors = enabled.map { loginAgent.apply($0, to: items) } ?? [:]
                return (loginAgent.statuses(), errors)
            }.value
            guard let self else { return }
            loginItems = statuses
            loginBusy = false
            if !errors.isEmpty {
                let names = items.filter { errors[$0] != nil }.map(\.name).joined(separator: "、")
                errorMessage = "\(names) 设置失败，\(errors.values.first ?? "请重试")"
            }
        }
    }

    func refresh() {
        reconcileRunningApps()
        requestStatus()
    }

    func launchAll() {
        errorMessage = nil
        reconcileRunningApps()
        for tool in Tool.allCases where !running.contains(tool) { launch(tool) }
        requestStatus()
    }

    func closeChildPanels(except target: Tool? = nil) {
        if let target {
            for tool in Tool.allCases where tool != target { send(.closePanel, to: tool) }
        } else {
            center.postNotificationName(Notification.Name("com.personal.toolhub.command"), object: nil,
                                        userInfo: ["tool": "all", "action": ToolCommand.closePanel.rawValue],
                                        deliverImmediately: true)
        }
        for tool in Tool.allCases where tool != target && pending[tool]?.action.opensAnchoredPanel == true {
            pending.removeValue(forKey: tool)
        }
    }

    func perform(_ action: ToolCommand, for tool: Tool, anchor: NSRect? = nil) {
        errorMessage = nil
        reconcileRunningApps()
        if ready.contains(tool), !launching.contains(tool) {
            pending.removeValue(forKey: tool)
            send(action, to: tool, anchor: anchor)
            return
        }
        let command = PendingCommand(action: action, anchor: anchor)
        pending[tool] = command
        if !running.contains(tool) { launch(tool) }
        probeReadiness(of: tool, id: command.id, attemptsLeft: 10)
    }

    private func probeReadiness(of tool: Tool, id: UUID, attemptsLeft: Int) {
        guard let command = pending[tool], command.id == id else { return }
        if attemptsLeft == 0 {
            pending.removeValue(forKey: tool)
            errorMessage = "\(tool.name) 未响应，请重试。"
            return
        }
        requestStatus()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { [weak self] in
            self?.probeReadiness(of: tool, id: id, attemptsLeft: attemptsLeft - 1)
        }
    }

    private func launch(_ tool: Tool) {
        guard launching.insert(tool).inserted else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        config.addsToRecentItems = false
        workspace.openApplication(at: tool.appURL, configuration: config) { [weak self] _, error in
            let message = error?.localizedDescription
            DispatchQueue.main.async {
                guard let self else { return }
                if let message {
                    self.launching.remove(tool)
                    self.pending.removeValue(forKey: tool)
                    self.errorMessage = "无法启动 \(tool.name)：\(message)"
                } else {
                    // Let AppKit finish bringing up the app before asking it to show a window.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                        guard let self else { return }
                        self.launching.remove(tool)
                        self.ready.remove(tool)
                        self.refresh()
                    }
                }
            }
        }
    }

    private func send(_ action: ToolCommand, to tool: Tool, anchor: NSRect? = nil) {
        var payload: [String: Any] = ["tool": tool.rawValue, "action": action.rawValue]
        if let anchor {
            payload["anchorX"] = Double(anchor.minX)
            payload["anchorY"] = Double(anchor.minY)
            payload["anchorW"] = Double(anchor.width)
            payload["anchorH"] = Double(anchor.height)
        }
        center.postNotificationName(Notification.Name("com.personal.toolhub.command"), object: nil,
                                    userInfo: payload, deliverImmediately: true)
    }

    private func requestStatus() {
        center.postNotificationName(Notification.Name("com.personal.toolhub.requestStatus"), object: nil,
                                    userInfo: nil, deliverImmediately: true)
    }

    @objc private nonisolated func workspaceChanged(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              Tool.allCases.contains(where: { $0.bundleID == app.bundleIdentifier }) else { return }
        DispatchQueue.main.async { [weak self] in self?.refresh() }
    }

    private func reconcileRunningApps() {
        for tool in Tool.allCases {
            let pid = NSRunningApplication.runningApplications(withBundleIdentifier: tool.bundleID)
                .first { !$0.isTerminated }?.processIdentifier
            guard runningPIDs[tool] != pid else { continue }
            runningPIDs[tool] = pid
            ready.remove(tool)
            switch tool {
            case .smoothdisplay: display = nil
            case .quicksnip: snip = nil
            case .swiftmos: mos = nil
            case .swiftlogi: logi = nil
            case .swiftglint: glint = nil
            }
        }
        let tools = Set(runningPIDs.keys)
        if tools != running { running = tools }
    }

    @objc private nonisolated func statusReceived(_ note: Notification) {
        guard let info = note.userInfo,
              let name = info["tool"] as? String, let tool = Tool(rawValue: name),
              let status = StatusUpdate(tool: tool, info: info) else { return }
        DispatchQueue.main.async { [weak self] in self?.applyStatus(status, for: tool) }
    }

    private func applyStatus(_ status: StatusUpdate, for tool: Tool) {
        if runningPIDs[tool] == nil { reconcileRunningApps() }
        guard runningPIDs[tool] != nil else { return }
        switch status {
        case .display(let summary): display = summary
        case .snip(let summary): snip = summary
        case .mos(let summary): mos = summary
        case .logi(let summary): logi = summary
        case .glint(let summary): glint = summary
        }
        if ready.insert(tool).inserted {
            log.debug("Received statusUpdate from \(tool.rawValue, privacy: .public)")
        }
        if !launching.contains(tool), let command = pending.removeValue(forKey: tool) {
            send(command.action, to: tool, anchor: command.anchor)
        }
    }

    @objc private func tick() {
        let previous = runningPIDs
        reconcileRunningApps()
        if runningPIDs != previous || !Set(runningPIDs.keys).isSubset(of: ready) { requestStatus() }
    }
}
