import AppKit

/// A button press can make a nonactivating panel lose key status just before
/// the action arrives. Treat that one follow-up as a dismissal. No event taps,
/// mouse position checks, scheduled tasks or tracking of other apps are needed.
struct StatusPress {
    enum Action { case open, close, toggleBar }

    private var focusLoss: ContinuousClock.Instant?
    private var lastAction: ContinuousClock.Instant?

    mutating func lostFocus(now: ContinuousClock.Instant = .now) {
        focusLoss = now
    }

    func shouldHandleReopen(now: ContinuousClock.Instant = .now) -> Bool {
        guard let lastAction else { return true }
        return now - lastAction >= .milliseconds(300)
    }

    mutating func action(
        panelOpen: Bool, option: Bool, now: ContinuousClock.Instant = .now
    ) -> Action {
        lastAction = now
        defer { focusLoss = nil }
        if option { return .toggleBar }
        if panelOpen { return .close }
        if let focusLoss, now - focusLoss < .milliseconds(300) { return .close }
        return .open
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = Settings()
    private let backdrop = Backdrop()
    private var item: NSStatusItem?
    private var panel: ControlPanel?
    private var restoringIcon = false
    private var press = StatusPress()
    var isIconVisible: Bool { item?.isVisible == true }
    var statusButton: NSStatusBarButton? { item?.button }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let wasHidden = settings.iconHidden
        let restoreOnLaunch = wasHidden && !Self.loginLaunch(NSAppleEventManager.shared().currentAppleEvent)
        if !wasHidden || restoreOnLaunch {
            installIcon()
        }
        backdrop.onLayoutChange = { [weak self] in self?.updateControls() }
        apply()
        if restoreOnLaunch { waitForIconPlacement() }
    }

    // This only reads our own launch reason. No Apple events are sent to another app.
    static func loginLaunch(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventID == kAEOpenApplication else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
            || event.paramDescriptor(forKeyword: keyAELaunchedAsLogInItem) != nil
    }

    private func installIcon() {
        guard item == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.item = item
        item.autosaveName = "Inkbar"
        if settings.iconHidden {
            settings.iconHidden = false
            item.isVisible = true
        }
        // A single action works for both mouse presses and keyboard activation.
        // On macOS 27 a tracking session may swallow the second press entirely.
        item.button?.target = self
        item.button?.action = #selector(pressItem)
        item.button?.sendAction(on: .leftMouseDown)
    }

    private func hideIcon() {
        guard let item else { return }
        dismiss()
        settings.iconHidden = true
        NSStatusBar.system.removeStatusItem(item)
        self.item = nil
    }

    func applicationWillTerminate(_ notification: Notification) {
        dismiss()
        backdrop.setEnabled(false)
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Reopening from Finder or Spotlight also works when other status items crowd us out.
        if item == nil {
            installIcon()
            apply()
            waitForIconPlacement()
        } else if !restoringIcon && press.shouldHandleReopen() {
            present()
        }
        return true
    }

    private static let placementNotifications = [
        NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didChangeScreenNotification,
    ]

    private func waitForIconPlacement() {
        restoringIcon = true
        for name in Self.placementNotifications {
            NotificationCenter.default.addObserver(self, selector: #selector(iconMoved), name: name, object: nil)
        }
        schedulePlacement()
        // The icon may be crowded out entirely. Still make the controls accessible.
        perform(#selector(placementTimedOut), with: nil, afterDelay: 0.3, inModes: [.common])
    }

    @objc private func iconMoved(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window.level == .statusBar else { return }
        schedulePlacement()
    }

    private func schedulePlacement() {
        // AppKit sometimes positions the icon vertically and horizontally in separate steps.
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(placeIfReady), object: nil)
        perform(#selector(placeIfReady), with: nil, afterDelay: 0.016, inModes: [.common])
    }

    @objc private func placeIfReady() {
        guard restoringIcon, ControlPanel.statusWindow(for: statusButton) != nil else { return }
        present()
    }

    @objc private func placementTimedOut() {
        if restoringIcon { present() }
    }

    private func stopWaitingForIcon() {
        guard restoringIcon else { return }
        restoringIcon = false
        for name in Self.placementNotifications {
            NotificationCenter.default.removeObserver(self, name: name, object: nil)
        }
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(placeIfReady), object: nil)
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(placementTimedOut), object: nil)
    }

    private func apply() {
        let enabled = settings.enabled
        updateBackdrop()
        if let button = item?.button {
            button.image = InkMark.image(enabled: enabled)
            button.setAccessibilityLabel("Inkbar")
            button.setAccessibilityValue(enabled ? "Black menu bar on" : "Black menu bar off")
            button.setAccessibilityHelp("Open Inkbar controls. Option-click to toggle.")
            button.toolTip = enabled ? "Inkbar • Option-click to turn off" : "Inkbar • Option-click to turn on"
        }
    }

    private func updateBackdrop() {
        backdrop.setEnabled(
            settings.enabled, cornerSize: settings.cornerSize, scope: settings.displayScope,
            roundBottom: settings.roundBottom)
        updateControls()
    }

    private func toggle() {
        settings.enabled.toggle()
        apply()
    }

    @objc private func pressItem() {
        activateStatusItem(option: NSEvent.modifierFlags.contains(.option))
    }

    func activateStatusItem(option: Bool) {
        switch press.action(panelOpen: panel != nil || restoringIcon, option: option) {
        case .open: present()
        case .close: dismiss()
        case .toggleBar:
            dismiss()
            toggle()
        }
    }

    private func updateControls() {
        panel?.controls.update(
            enabled: settings.enabled, activeDisplays: backdrop.windows.count,
            reducedTransparency: NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency,
            cornerSize: settings.cornerSize, displayScope: settings.displayScope, roundBottom: settings.roundBottom)
    }

    private func present() {
        stopWaitingForIcon()
        if panel == nil {
            let controls = Controls(
                toggle: { [weak self] in self?.toggle() },
                changeCorners: { [weak self] size in
                    self?.settings.cornerSize = size
                    self?.updateBackdrop()
                },
                changeBottom: { [weak self] on in
                    self?.settings.roundBottom = on
                    self?.updateBackdrop()
                },
                changeDisplays: { [weak self] scope in
                    self?.settings.displayScope = scope
                    self?.updateBackdrop()
                },
                hideIcon: { [weak self] in self?.hideIcon() },
                reset: { [weak self] in
                    self?.settings.resetAppearance()
                    self?.apply()
                },
                quit: { NSApp.terminate(nil) }
            )
            panel = ControlPanel(controls: controls)
            panel?.onDismiss = { [weak self] reason in
                self?.dismiss(lostFocus: reason == .focusLoss)
            }
        }
        updateControls()
        panel?.present(under: ControlPanel.statusWindow(for: statusButton))
    }

    private func dismiss(lostFocus: Bool = false) {
        stopWaitingForIcon()
        guard let closing = panel else { return }
        if lostFocus { press.lostFocus() }
        panel = nil
        closing.onDismiss = nil
        closing.close()
    }
}
