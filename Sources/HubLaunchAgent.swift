import Foundation
import ServiceManagement

// Not all login items speak the menu-bar status protocol.
enum LoginItem: Hashable, Identifiable, Sendable {
    case hub, child(Tool), swiftdown, sync, tick, hud

    static let all: [Self] = [.hub, .swiftdown] + Tool.allCases.map(Self.child) + [.sync, .tick, .hud]
    var id: String {
        switch self {
        case .hub: "com.personal.toolhub"
        case .child(let tool): tool.bundleID
        case .swiftdown: "com.personal.swiftdown"
        case .sync: "com.personal.swiftsync"
        case .tick: "com.personal.swifttick"
        case .hud: "local.personal.agentquota"
        }
    }

    var name: String {
        switch self {
        case .hub: "ToolHub"
        case .child(let tool): tool.name
        case .swiftdown: "SwiftDown"
        case .sync: "SwiftSync"
        case .tick: "SwiftTick"
        case .hud: "SwiftHUD"
        }
    }

    var appURL: URL { appURL(in: URL(fileURLWithPath: "/Applications", isDirectory: true)) }

    func appURL(in directory: URL) -> URL {
        let current = directory.appendingPathComponent("\(name).app", isDirectory: true)
        // ToolHub may be updated before the HUD on another Mac.
        guard self == .hud, !FileManager.default.fileExists(atPath: current.path) else { return current }
        let legacy = directory.appendingPathComponent("Agent HUD Personal.app", isDirectory: true)
        return FileManager.default.fileExists(atPath: legacy.path) ? legacy : current
    }

    var arguments: [String] {
        let open = ["/usr/bin/open", "-g", "-a", appURL.path]
        switch self {
        case .swiftdown, .hud: return open + ["--args", "--background"]
        case .tick: return [appURL.appendingPathComponent("Contents/MacOS/SwiftTick").path, "--background"]
        case .sync: return [appURL.appendingPathComponent("Contents/MacOS/SwiftSync").path]
        default: return open
        }
    }
}

enum LoginStatus: Equatable, Sendable {
    case enabled, disabled, approval, unavailable(String)
    var canChange: Bool {
        if case .unavailable = self { return false }
        return true
    }
    var selected: Bool { self == .enabled || self == .approval }
}

struct HubLaunchAgent: Sendable {
    var directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents")
    var installed: @Sendable (LoginItem) -> Bool = { item in
        let bundle = Bundle(url: item.appURL)
        return bundle?.bundleIdentifier == item.id && bundle?.executableURL.map {
            FileManager.default.isExecutableFile(atPath: $0.path)
        } == true
    }
    var needsApproval: @Sendable (URL) -> Bool = { SMAppService.statusForLegacyPlist(at: $0) == .requiresApproval }
    var enableTick: @Sendable () throws -> Void = {
        // SwiftTick disables this label when the user turns it off in its own menu.
        _ = try run(URL(fileURLWithPath: "/bin/launchctl"), ["enable", "gui/\(getuid())/\(LoginItem.tick.id)"])
    }
    var quickSnip: @Sendable (Bool?) throws -> LoginStatus = { enabled in
        let app = LoginItem.child(.quicksnip).appURL
        guard let bundle = Bundle(url: app), bundle.object(forInfoDictionaryKey: "QuickSnipLoginItemCLI") as? Bool == true,
              let executable = bundle.executableURL else { return .unavailable("需更新 QuickSnip") }
        let output = try run(executable, ["--login-item", enabled.map { $0 ? "on" : "off" } ?? "status"])
        switch output {
        case "enabled": return .enabled
        case "disabled": return .disabled
        case "approval": return .approval
        default: throw LoginError("QuickSnip 未返回登录项状态")
        }
    }

    private struct LoginError: LocalizedError {
        var errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    private static func run(_ exe: URL, _ args: [String]) throws -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = exe
        process.arguments = args
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
        if finished.wait(timeout: .now() + 8) == .timedOut {
            process.terminate()
            throw LoginError("登录项操作超时")
        }
        guard process.terminationStatus == 0 else { throw LoginError("请检查系统设置中的登录项") }
        return String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func url(for item: LoginItem) -> URL { directory.appendingPathComponent("\(item.id).plist") }

    func read(_ item: LoginItem) -> LoginStatus {
        guard installed(item) else { return .unavailable("未安装") }
        do {
            if item == .child(.quicksnip) { return try quickSnip(nil) }
            let url = url(for: item)
            if (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil {
                return .unavailable("自定义登录项")
            }
            guard FileManager.default.fileExists(atPath: url.path) else { return .disabled }
            // Never replace a manually configured job that happens to share a label.
            guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                return .unavailable("自定义登录项")
            }
            let data = try Data(contentsOf: url)
            guard let job = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                  job["Label"] as? String == item.id, job["RunAtLoad"] as? Bool == true,
                  Set(job.keys).isSubset(of: ["Label", "ProgramArguments", "RunAtLoad", "KeepAlive",
                                              "ProcessType", "LimitLoadToSessionType"]),
                  job["KeepAlive"] == nil || job["KeepAlive"] as? Bool == false,
                  job["ProcessType"] == nil || job["ProcessType"] as? String == "Interactive",
                  job["LimitLoadToSessionType"] == nil || job["LimitLoadToSessionType"] as? String == "Aqua",
                  let args = job["ProgramArguments"] as? [String],
                  args == item.arguments || (item == .child(.swiftlogi) && args == ["/usr/bin/open", "-g", item.appURL.path])
            else { return .unavailable("自定义登录项") }
            return needsApproval(url) ? .approval : .enabled
        } catch { return .unavailable("读取失败") }
    }

    func statuses() -> [LoginItem: LoginStatus] {
        Dictionary(uniqueKeysWithValues: LoginItem.all.map { ($0, read($0)) })
    }

    func apply(_ enabled: Bool, to items: [LoginItem]) -> [LoginItem: String] {
        var failures: [LoginItem: String] = [:]
        for item in items {
            do { try set(enabled, for: item) }
            catch { failures[item] = error.localizedDescription }
        }
        return failures
    }

    func set(_ enabled: Bool, for item: LoginItem) throws {
        let current = read(item)
        guard current.canChange else { throw LoginError("登录项不可用") }
        guard current.selected != enabled else { return }
        if item == .child(.quicksnip) {
            // Only QuickSnip can manage its own SMAppService.mainApp registration.
            guard try quickSnip(enabled).selected == enabled else { throw LoginError("QuickSnip 未完成设置") }
            return
        }

        // RunAtLoad takes effect on the next login. Bootstrapping or unloading a
        // live job here could start an app or terminate the user's current work.
        let url = url(for: item)
        let files = FileManager.default
        if enabled {
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            var job: [String: Any] = [
                "Label": item.id, "ProgramArguments": item.arguments, "RunAtLoad": true,
                "LimitLoadToSessionType": "Aqua"
            ]
            if item == .sync || item == .tick { job["ProcessType"] = "Interactive" }
            var data = try PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0)
            if item == .hud, let xml = String(data: data, encoding: .utf8) {
                // SwiftHUD and older builds share this LaunchAgent marker.
                data = Data(xml.replacingOccurrences(of: "<plist ", with: "<!-- Agent HUD autostart -->\n<plist ").utf8)
            }
            try data.write(to: url, options: .atomic)
            if item == .tick {
                do { try enableTick() } catch { try? files.removeItem(at: url); throw error }
            }
        } else {
            try files.removeItem(at: url)
        }
    }
}
