// swiftc Sources/{ToolHubState,HubLaunchAgent,PermissionGuide}.swift Tests/PermissionGuideTests.swift -o /tmp/test-guide
import AppKit

@main
struct PermissionGuideTests {
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let state = ToolHubState()
        precondition(Tool.swiftmos.permissionPane?.key == "Privacy_Accessibility")
        precondition(Tool.swiftglint.permissionPane?.key == "Privacy_Accessibility")
        precondition(Tool.quicksnip.permissionPane?.key == "Privacy_ScreenCapture")
        // SwiftLogi has its own guidance and must not get a second window.
        for tool in [Tool.swiftlogi, .smoothdisplay] {
            precondition(PermissionGuide.makePanel(for: tool, state: state) == nil)
        }
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        for tool in [Tool.swiftmos, .swiftglint, .quicksnip] {
            let panel = PermissionGuide.makePanel(for: tool, state: state)!
            precondition(!panel.isVisible && panel.styleMask.contains(.nonactivatingPanel))
            precondition(!panel.hidesOnDeactivate && panel.level == .floating)
            let stack = panel.contentView as! NSStackView
            stack.layoutSubtreeIfNeeded()
            let source = stack.arrangedSubviews.first as! PermissionPath
            precondition(source.frame.width > 90 && source.frame.height > 15)
            precondition(stack.frame.width >= 200 && stack.frame.height > 60)
            let buttons = stack.arrangedSubviews.last as! NSStackView
            precondition((buttons.arrangedSubviews.last as? NSButton)?.target === source)
            precondition((buttons.arrangedSubviews.first as? NSButton)?.target === state)
            board.clearContents()
            let unrelated = NSPathControl()
            unrelated.url = URL(fileURLWithPath: "/Applications")
            precondition(!source.pathControl(source, shouldDrag: unrelated.pathItems.last!, with: board))
            precondition(source.pathItems.count == 1)
            precondition(source.pathControl(source, shouldDrag: source.pathItems[0], with: board))
            precondition(board.string(forType: .fileURL) == tool.appURL.absoluteString)
            print("PASS", tool.name, stack.frame.size, "offscreen guide, scoped drag source, settings and stop targets")
        }
    }
}
