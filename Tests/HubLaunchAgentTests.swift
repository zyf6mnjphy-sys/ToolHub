// From the ToolHub directory:
// swiftc -swift-version 5 Sources/ToolHubState.swift Sources/HubLaunchAgent.swift \
//   Tests/HubLaunchAgentTests.swift -o "$TMPDIR/HubLaunchAgentTests" && "$TMPDIR/HubLaunchAgentTests"
import Foundation

private struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

private func check(_ condition: @autoclosure () throws -> Bool, _ message: String,
                   line: UInt = #line) throws {
    guard try condition() else { throw Failure("Line \(line): \(message)") }
}

private func mustFail(_ operation: () throws -> Void, line: UInt = #line) throws {
    do { try operation() } catch { return }
    throw Failure("Line \(line): Expected a rejected change")
}

// Each fixture is used synchronously by one test. No system service or app is invoked.
private final class Fixture: @unchecked Sendable {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("ToolHubTests-\(UUID().uuidString)", isDirectory: true)
    var missing: Set<LoginItem> = []
    var approval: Set<String> = []
    var quickState: LoginStatus = .disabled
    var quickWrites: [Bool] = []
    var quickRefusesChange = false
    var tickCalls = 0
    var tickFails = false

    var agent: HubLaunchAgent {
        HubLaunchAgent(directory: directory, installed: { !self.missing.contains($0) },
                       needsApproval: { self.approval.contains($0.lastPathComponent) },
                       enableTick: {
                           self.tickCalls += 1
                           if self.tickFails { throw Failure("Simulated SwiftTick failure") }
                       }, quickSnip: { enabled in
                           if let enabled {
                               self.quickWrites.append(enabled)
                               if !self.quickRefusesChange { self.quickState = enabled ? .enabled : .disabled }
                           }
                           return self.quickState
                       })
    }

    func run(_ test: (Fixture) throws -> Void) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        try test(self)
    }
}

@main
private enum HubLaunchAgentTests {
    static let quick = LoginItem.child(.quicksnip)

    static func main() throws {
        try Fixture().run(singleAndApproval)
        try Fixture().run(allAndArguments)
        try Fixture().run(hudRename)
        try Fixture().run(quickSnip)
        try Fixture().run(existingAndMissing)
        try Fixture().run(foreignFiles)
        try Fixture().run(symbolicLinks)
        try Fixture().run(partialFailure)
        print("PASS: 8 isolated ToolHub login-item tests")
    }

    static func singleAndApproval(_ f: Fixture) throws {
        let a = f.agent
        let item = LoginItem.child(.smoothdisplay)
        try check(a.read(item) == .disabled, "Unexpected initial state")
        try a.set(true, for: item)
        try check(f.agent.read(item) == .enabled, "Fresh reader missed the file")
        try check(a.statuses().values.filter(\.selected).count == 1, "Changed another app")
        f.approval.insert(a.url(for: item).lastPathComponent)
        try check(a.read(item) == .approval && a.read(item).selected, "Pending approval was lost")
        try a.set(true, for: item)
        try check(a.read(item) == .approval, "Repeated enable must not bypass approval")
        try a.set(false, for: item)
        try a.set(false, for: item)
        try check(f.agent.read(item) == .disabled, "Repeated disable must be harmless")
    }

    static func allAndArguments(_ f: Fixture) throws {
        let a = f.agent
        let items = LoginItem.all
        try check(items.count == 10 && Set(items.map(\.id)).count == 10, "Expected 10 distinct labels")
        try check(a.apply(true, to: items).isEmpty, "Enable all failed")
        try check(f.agent.statuses().values.allSatisfy { $0 == .enabled }, "Incomplete enable")
        for item in items where item != quick {
            let file = f.directory.appendingPathComponent("\(item.id).plist")
            let data = try Data(contentsOf: file)
            let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
            try check(plist?["Label"] as? String == item.id && plist?["RunAtLoad"] as? Bool == true,
                      "Invalid launch job for \(item.name)")
            try check(plist?["LimitLoadToSessionType"] as? String == "Aqua", "Missing GUI session constraint")
            if item == .hud {
                try check(String(decoding: data, as: UTF8.self).contains("<!-- Agent HUD autostart -->"),
                          "SwiftHUD cannot recognize its own plist")
            }
            let expected: [String]
            switch item {
            case .tick: expected = ["/Applications/SwiftTick.app/Contents/MacOS/SwiftTick", "--background"]
            case .sync: expected = ["/Applications/SwiftSync.app/Contents/MacOS/SwiftSync"]
            case .swiftdown, .hud:
                expected = ["/usr/bin/open", "-g", "-a", item.appURL.path, "--args", "--background"]
            default: expected = ["/usr/bin/open", "-g", "-a", "/Applications/\(item.name).app"]
            }
            try check(plist?["ProgramArguments"] as? [String] == expected, "Wrong arguments for \(item.name)")
            if item == .sync || item == .tick {
                try check(plist?["ProcessType"] as? String == "Interactive", "Missing interactive process type")
            }
        }
        try check(a.apply(true, to: items).isEmpty, "Repeated enable failed")
        try check(f.tickCalls == 1 && f.quickWrites == [true], "Repeated external calls")
        try check(a.apply(false, to: items).isEmpty, "Disable all failed")
        try check(f.agent.statuses().values.allSatisfy { $0 == .disabled }, "Incomplete disable")
        try check(try FileManager.default.contentsOfDirectory(atPath: f.directory.path).isEmpty, "Leftover plists")
    }

    static func hudRename(_ f: Fixture) throws {
        let item = LoginItem.hud
        try check(item.name == "SwiftHUD" && item.id == "local.personal.agentquota", "HUD identity changed")
        let legacy = f.directory.appendingPathComponent("Agent HUD Personal.app", isDirectory: true)
        let current = f.directory.appendingPathComponent("SwiftHUD.app", isDirectory: true)
        try check(item.appURL(in: f.directory) == current, "Missing HUD should default to SwiftHUD")
        try FileManager.default.createDirectory(at: legacy, withIntermediateDirectories: false)
        try check(item.appURL(in: f.directory) == legacy, "Legacy HUD not recognized")
        try FileManager.default.createDirectory(at: current, withIntermediateDirectories: false)
        try check(item.appURL(in: f.directory) == current, "SwiftHUD should take precedence")
        try FileManager.default.removeItem(at: legacy)
        try check(item.appURL(in: f.directory) == current, "SwiftHUD not recognized after upgrade")
    }

    static func quickSnip(_ f: Fixture) throws {
        let a = f.agent
        f.quickState = .enabled
        try check(a.read(quick) == .enabled, "Existing app registration ignored")
        try a.set(true, for: quick)
        try check(f.quickWrites.isEmpty, "Duplicate registration")
        f.quickState = .approval
        try a.set(false, for: quick)
        try check(a.read(quick) == .disabled && f.quickWrites == [false], "Did not cancel pending registration")
        try a.set(true, for: quick)
        try check(!FileManager.default.fileExists(atPath: a.url(for: quick).path), "Duplicate QuickSnip plist")
    }

    static func existingAndMissing(_ f: Fixture) throws {
        let item = LoginItem.child(.swiftlogi)
        let a = f.agent
        let original: [String: Any] = ["Label": item.id, "RunAtLoad": true, "LimitLoadToSessionType": "Aqua",
                                       "ProgramArguments": ["/usr/bin/open", "-g", "/Applications/SwiftLogi.app"]]
        let data = try PropertyListSerialization.data(fromPropertyList: original, format: .binary, options: 0)
        try data.write(to: a.url(for: item))
        try check(a.read(item) == .enabled, "Failed to recognize SwiftLogi's existing format")
        try a.set(true, for: item)
        f.missing.insert(item)
        try check(!a.read(item).canChange, "Allowed an uninstalled app")
        try mustFail { try a.set(false, for: item) }
        try check(try Data(contentsOf: a.url(for: item)) == data, "Existing file was changed")
    }

    static func foreignFiles(_ f: Fixture) throws {
        let item = LoginItem.hub
        let a = f.agent
        let file = a.url(for: item)
        let valid: [String: Any] = ["Label": item.id, "RunAtLoad": true, "ProgramArguments": item.arguments]
        let changes: [[String: Any]] = [
            ["Label": "other.app"], ["RunAtLoad": false], ["ProgramArguments": ["/custom/tool"]],
            ["Program": "/custom/tool"], ["KeepAlive": true], ["StartInterval": 42],
            ["ProcessType": "Background"], ["LimitLoadToSessionType": "LoginWindow"],
            ["EnvironmentVariables": ["CUSTOM": "1"]]
        ]
        var samples = [Data("malformed".utf8)]
        for change in changes {
            let job = valid.merging(change) { _, value in value }
            samples.append(try PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0))
        }
        for (index, data) in samples.enumerated() {
            try data.write(to: file)
            try check(!a.read(item).canChange, "Accepted foreign job \(index)")
            try mustFail { try a.set(true, for: item) }
            try mustFail { try a.set(false, for: item) }
            try check(try Data(contentsOf: file) == data, "Modified foreign job \(index)")
        }
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        try check(!a.read(item).canChange, "Accepted a directory in place of a job")
        try mustFail { try a.set(false, for: item) }
        try check(FileManager.default.fileExists(atPath: file.path), "Removed a directory")
    }

    static func symbolicLinks(_ f: Fixture) throws {
        let a = f.agent
        let file = a.url(for: .hub)
        let target = f.directory.appendingPathComponent("other.plist")
        try a.set(true, for: .hub)
        try FileManager.default.moveItem(at: file, to: target)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: target)
        for dangling in [false, true] {
            if dangling { try FileManager.default.removeItem(at: target) }
            try check(!a.read(.hub).canChange, "Accepted symbolic link")
            try mustFail { try a.set(true, for: .hub) }
            try mustFail { try a.set(false, for: .hub) }
            try check(try FileManager.default.destinationOfSymbolicLink(atPath: file.path) == target.path,
                      "Replaced symbolic link")
        }
    }

    static func partialFailure(_ f: Fixture) throws {
        let a = f.agent
        f.missing = [.sync]
        f.tickFails = true
        let failures = a.apply(true, to: LoginItem.all)
        try check(Set(failures.keys) == [.sync, .tick], "Wrong failed items")
        let after = f.agent.statuses()
        try check(after[.tick] == .disabled && after[.hud] == .enabled, "Failed to roll back or continue")
        try check(after.values.filter(\.selected).count == 8, "Unexpected partial count")
        f.quickRefusesChange = true
        let selected = LoginItem.all.filter { after[$0]?.selected == true }
        try check(Set(a.apply(false, to: selected).keys) == [quick], "QuickSnip failure not reported")
        let final = f.agent.statuses()
        try check(final[quick] == .enabled && final.values.filter(\.selected).count == 1, "Incorrect partial disable")
    }
}
