import AppKit

/// The panel is separate from the passive black strips. It exists only while the user is
/// interacting with Inkbar and never takes ownership of the foreground app's menu bar.
@MainActor
final class ControlPanel: NSPanel {
    enum DismissReason { case focusLoss, escape }
    let controls: Controls
    var onDismiss: ((DismissReason) -> Void)?

    init(controls: Controls) {
        self.controls = controls
        _ = controls.view
        let rect = NSRect(origin: .zero, size: controls.preferredContentSize)
        super.init(
            contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        title = "Inkbar"
        isReleasedWhenClosed = false
        isFloatingPanel = true
        isOpaque = false
        backgroundColor = .clear
        isMovable = false
        hasShadow = true
        animationBehavior = .none
        hidesOnDeactivate = false
        level = .statusBar
        collectionBehavior = [.transient, .canJoinAllSpaces, .ignoresCycle, .fullScreenAuxiliary]
        let glass = NSGlassEffectView(frame: rect)
        glass.cornerRadius = 24
        glass.contentView = controls.view
        contentView = glass
        controls.view.autoresizingMask = [.width, .height]
        initialFirstResponder = controls.blackSwitch
        autorecalculatesKeyViewLoop = true
        controls.sizeChanged = { [weak self] size in
            guard let self else { return }
            let top = self.frame.maxY
            self.setFrame(
                NSRect(x: self.frame.minX, y: top - size.height, width: size.width, height: size.height),
                display: true)
        }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// AppKit can expose a zero-height or offscreen window while restoring an icon.
    /// A frame merely intersecting the screen is not enough to place the panel.
    static func isMenuBarFrame(_ frame: CGRect, on display: CGRect, visible: CGRect) -> Bool {
        // The temporary frame can reach the menu bar at the left edge before
        // AppKit sets the item's horizontal position.
        guard !frame.isEmpty, !visible.isEmpty, (12...96).contains(frame.height),
            frame.minX > display.minX, frame.maxX <= display.maxX + 1,
            frame.maxY <= display.maxY + 1,
            display.contains(CGPoint(x: frame.midX, y: frame.midY))
        else { return false }
        // Auto-hide can leave no reserved inset even while the menu is revealed.
        let depth = max(frame.height, min(96, display.maxY - visible.maxY))
        return frame.midY >= display.maxY - depth
    }

    static func statusWindow(for button: NSStatusBarButton?) -> NSWindow? {
        func usable(_ window: NSWindow) -> Bool {
            guard window.isVisible, let screen = window.screen else { return false }
            return isMenuBarFrame(window.frame, on: screen.frame, visible: screen.visibleFrame)
        }
        if let direct = button?.window, usable(direct) { return direct }
        // On macOS 27 the button can be detached while its visible counterpart
        // already exists. Inkbar owns one status item. Only consider our own windows.
        return NSApp.windows.first {
            $0.level == .statusBar && !($0 is ControlPanel) && usable($0)
        }
    }

    func present(under anchor: NSWindow?) {
        if let screen = anchor?.screen ?? NSScreen.main ?? NSScreen.screens.first {
            setFrameOrigin(Self.origin(for: frame.size, anchor: anchor?.frame, in: screen.visibleFrame))
        } else {
            center()
        }
        makeKeyAndOrderFront(nil)
    }

    static func origin(for size: CGSize, anchor: CGRect?, in visible: CGRect) -> CGPoint {
        let midpoint = anchor?.midX ?? visible.midX
        let x = min(midpoint - size.width / 2, visible.maxX - size.width - 6)
        let top = min(anchor?.minY ?? visible.maxY, visible.maxY)
        return CGPoint(x: max(x.rounded(), visible.minX + 6), y: max(visible.minY + 6, top - size.height - 6))
    }

    override func resignKey() {
        super.resignKey()
        onDismiss?(.focusLoss)
    }

    override func cancelOperation(_ sender: Any?) { onDismiss?(.escape) }
}
