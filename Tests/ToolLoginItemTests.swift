// swiftc -swift-version 5 Sources/ToolHubState.swift Sources/HubLaunchAgent.swift \
//   Tests/ToolLoginItemTests.swift -o /tmp/test-tool-login-items
import Foundation

@main
struct ToolLoginItemTests {
    static func main() {
        let tools: [Tool] = [.smoothdisplay, .quicksnip, .swiftmos, .swiftlogi, .swiftglint]
        precondition(Tool.allCases == tools, "Expected exactly the five merged tools")
        precondition(Tool(rawValue: "swiftdown") == nil, "SwiftDown must stay standalone")
        precondition(!Tool.allCases.contains { $0.bundleID == "com.personal.swiftdown" })

        let expected = [
            ("ToolHub", "com.personal.toolhub"),
            ("SwiftDown", "com.personal.swiftdown"),
            ("SmoothDisplay", "com.local.SmoothDisplay"),
            ("QuickSnip", "com.quicksnip.app"),
            ("SwiftMos", "com.personal.swiftmos"),
            ("SwiftLogi", "com.personal.swiftlogi"),
            ("SwiftGlint", "com.personal.swiftglint"),
            ("SwiftSync", "com.personal.swiftsync"),
            ("SwiftTick", "com.personal.swifttick"),
            ("SwiftHUD", "local.personal.agentquota")
        ]
        precondition(LoginItem.all.map(\.name) == expected.map { $0.0 }, "Login item names changed")
        precondition(LoginItem.all.map(\.id) == expected.map { $0.1 }, "Login item identities changed")
        precondition(Set(LoginItem.all).count == expected.count, "Duplicate login items")
        let children = LoginItem.all.compactMap { item -> Tool? in
            guard case .child(let tool) = item else { return nil }
            return tool
        }
        precondition(children == tools, "Only merged tools should be child login items")
        precondition(LoginItem.all.contains(.swiftdown), "SwiftDown login item is missing")
        precondition(LoginItem.swiftdown.appURL.path == "/Applications/SwiftDown.app")
        precondition(LoginItem.swiftdown.arguments == [
            "/usr/bin/open", "-g", "-a", "/Applications/SwiftDown.app", "--args", "--background"
        ], "SwiftDown must still launch in the background at login")
        print("PASS: five merged tools and ten login items, including standalone SwiftDown with --background")
    }
}
