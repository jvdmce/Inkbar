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

    func present(under button: NSStatusBarButton?) {
        let anchor = button?.window
        if let screen = anchor?.screen ?? NSScreen.main ?? NSScreen.screens.first {
            let frame = anchor.flatMap { $0.frame.intersects(screen.frame) ? $0.frame : nil }
            let origin = Self.origin(for: self.frame.size, anchor: frame, in: screen.visibleFrame)
            setFrameOrigin(origin)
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
