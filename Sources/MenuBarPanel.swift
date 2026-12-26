import AppKit
import SwiftUI

@MainActor
final class MenuBarPanel: NSObject, NSWindowDelegate {
    private var panel: KeyablePanel?
    private var outsideClick: Any?
    private var escapeKey: Any?

    var isVisible: Bool { panel?.isVisible == true }

    func show(content: HubPopoverView, under anchor: NSRect) {
        close()
        let hosting = NSHostingView(rootView: content)
        hosting.translatesAutoresizingMaskIntoConstraints = false
        let material = NSVisualEffectView()
        material.material = .popover
        material.state = .active
        material.blendingMode = .behindWindow
        material.wantsLayer = true
        material.layer?.cornerRadius = 12
        material.layer?.masksToBounds = true
        material.layer?.borderWidth = 0.75
        material.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.35).cgColor
        material.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: material.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: material.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: material.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: material.bottomAnchor)
        ])
        hosting.layoutSubtreeIfNeeded()
        let window = KeyablePanel(contentRect: frame(for: hosting.fittingSize, under: anchor),
                                  styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.hidesOnDeactivate = false
        window.level = .popUpMenu
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        window.contentView = material
        window.delegate = self
        panel = window

        hosting.rootView.layoutChanged = { [weak self, weak window, weak hosting] in
            DispatchQueue.main.async {
                guard let self, let window, let hosting, self.panel === window, window.isVisible else { return }
                hosting.layoutSubtreeIfNeeded()
                window.setFrame(self.frame(for: hosting.fittingSize, under: anchor), display: true)
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.close()
        }
        escapeKey = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak window] event in
            guard event.window === window, event.keyCode == 53 else { return event }
            self?.close()
            return nil
        }
    }

    private func frame(for size: NSSize, under anchor: NSRect) -> NSRect {
        let center = NSPoint(x: anchor.midX, y: anchor.midY)
        let screen = NSScreen.screens.first { $0.frame.contains(center) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let x = min(max(anchor.midX - size.width / 2, visible.minX + 8),
                    max(visible.minX + 8, visible.maxX - size.width - 8))
        let y = max(visible.minY + 8, min(anchor.minY - 5, visible.maxY) - size.height)
        return NSRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height)
    }

    func close() {
        if let outsideClick { NSEvent.removeMonitor(outsideClick) }
        if let escapeKey { NSEvent.removeMonitor(escapeKey) }
        outsideClick = nil
        escapeKey = nil
        panel?.delegate = nil
        panel?.orderOut(nil)
        panel = nil
    }

    func windowDidResignKey(_ notification: Notification) {
        if notification.object as? NSPanel === panel { close() }
    }
}

private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
