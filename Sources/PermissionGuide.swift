import AppKit

// SwiftLogi already presents its own input monitoring guide, including a drag source.
extension Tool {
    var permissionPane: (name: String, key: String)? {
        switch self {
        case .swiftmos, .swiftglint: ("辅助功能", "Privacy_Accessibility")
        case .quicksnip: ("屏幕录制", "Privacy_ScreenCapture")
        default: nil
        }
    }
}

@MainActor
final class PermissionGuide {
    private var window: NSPanel?
    private var delay: Task<Void, Never>?

    func update(for request: Tool?, state: ToolHubState) {
        delay?.cancel()
        window?.orderOut(nil)
        window = nil
        guard let tool = request, tool.permissionPane != nil else { return }
        // AX prompts are asynchronous. A false return does not tell us if an
        // alert is on screen. Never activate Finder or cover the native alert.
        delay = Task { [weak self, weak state] in
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            guard let self, let state, state.permissions.requested == tool,
                  state.permissionGranted(tool) == false,
                  let panel = Self.makePanel(for: tool, state: state) else { return }
            window = panel
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main {
                let frame = screen.visibleFrame
                panel.setFrameOrigin(NSPoint(x: frame.minX + 16, y: frame.minY + 16))
            }
            panel.orderFrontRegardless()
        }
    }

    static func makePanel(for tool: Tool, state: ToolHubState) -> NSPanel? {
        guard let pane = tool.permissionPane else { return nil }
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 310, height: 110),
                            styleMask: [.titled, .nonactivatingPanel, .utilityWindow],
                            backing: .buffered, defer: false)
        panel.title = "ToolHub · \(tool.name) · \(pane.name)"
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]

        let path = PermissionPath(tool)
        let hint = NSTextField(labelWithString: "若列表中没有 \(tool.name)，将上方图标拖入列表。")
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        let buttons = NSStackView()
        buttons.spacing = 6
        let stop = NSButton(title: "停止", target: state, action: #selector(ToolHubState.stopPermissions))
        buttons.addArrangedSubview(stop)
        if state.permissions.remaining.count > 1 {
            buttons.addArrangedSubview(NSButton(title: "跳过", target: state, action: #selector(ToolHubState.skipPermission)))
        }
        let settings = NSButton(title: "打开\(pane.name)", target: path, action: #selector(PermissionPath.openSettings))
        buttons.addArrangedSubview(settings)
        let stack = NSStackView(views: [path, hint, buttons])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 7
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
        panel.contentView = stack
        panel.setContentSize(stack.fittingSize)
        return panel
    }
}

// Use a file URL exactly like dragging an application from Finder. Limit the
// source to the requested app, even if AppKit expands the path automatically.
@MainActor
final class PermissionPath: NSPathControl, NSPathControlDelegate {
    private let tool: Tool

    init(_ tool: Tool) {
        self.tool = tool
        super.init(frame: .zero)
        url = tool.appURL
        if let app = pathItems.last { pathItems = [app] }
        delegate = self
        isEditable = false
        toolTip = "拖动 \(tool.name) 到权限列表"
        setDraggingSourceOperationMask(.copy, forLocal: false)
        widthAnchor.constraint(equalToConstant: 182).isActive = true
        heightAnchor.constraint(equalToConstant: 26).isActive = true
    }

    required init?(coder: NSCoder) { nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func pathControl(_ pathControl: NSPathControl, shouldDrag pathItem: NSPathControlItem,
                     with pasteboard: NSPasteboard) -> Bool {
        guard pathItem.url?.standardizedFileURL.path == tool.appURL.standardizedFileURL.path else { return false }
        return pasteboard.setString(tool.appURL.absoluteString, forType: .fileURL)
    }

    @objc func openSettings() {
        guard let pane = tool.permissionPane else { return }
        var identifiers = ["com.apple.preference.security"]
        if #available(macOS 27.3, *) { identifiers.insert("com.apple.settings.PrivacySecurity.extension", at: 0) }
        for identifier in identifiers {
            if let link = URL(string: "x-apple.systempreferences:\(identifier)?\(pane.key)"),
               NSWorkspace.shared.open(link) { return }
        }
        NSWorkspace.shared.activateFileViewerSelecting([tool.appURL])
    }
}
