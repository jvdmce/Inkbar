import AppKit

/// AppKit frames are in points with a bottom-left origin, even for screens above the primary one.
/// The reserved top inset includes both the menu and the camera housing on a MacBook.
struct DisplayLayout: Equatable {
    let id: CGDirectDisplayID
    let frame: CGRect
    let visibleFrame: CGRect
    var isBuiltIn = false

    var strip: CGRect? {
        let inset = frame.maxY - visibleFrame.maxY
        // Ignore tiny auto-hide margins and invalid intermediate frames during reconfiguration.
        guard frame.width > 0, visibleFrame.height > 0, (12...96).contains(inset),
            frame.intersects(visibleFrame)
        else { return nil }
        return CGRect(x: frame.minX, y: visibleFrame.maxY, width: frame.width, height: inset)
    }

    // A presentation can hide the menu before visibleFrame catches up. The presentation
    // flags don't identify a display, so never use them to turn off a second desktop.
    static func eligible(
        _ screens: [DisplayLayout], separateSpaces: Bool,
        options: NSApplication.PresentationOptions
    ) -> [DisplayLayout] {
        let independent = separateSpaces && screens.count > 1
        if !independent && !options.intersection([.hideMenuBar, .autoHideMenuBar]).isEmpty {
            return []
        }
        return independent ? screens : Array(screens.prefix(1))
    }

    @MainActor static func current() -> [DisplayLayout] {
        let screens = NSScreen.screens.compactMap { screen -> DisplayLayout? in
            guard let id = screen.cgDirectDisplayID else { return nil }
            return DisplayLayout(
                id: id, frame: screen.frame, visibleFrame: screen.visibleFrame,
                isBuiltIn: CGDisplayIsBuiltin(id) != 0)
        }
        return eligible(
            screens, separateSpaces: NSScreen.screensHaveSeparateSpaces,
            options: NSApp.currentSystemPresentationOptions)
    }
}

@MainActor
class BackdropWindow: NSWindow {
    init(frame: CGRect, color: NSColor, level: NSWindow.Level) {
        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        hasShadow = false
        backgroundColor = color
        isOpaque = color.alphaComponent == 1
        ignoresMouseEvents = true
        isMovable = false
        canHide = false
        hidesOnDeactivate = false
        animationBehavior = .none
        isExcludedFromWindowsMenu = true
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        self.level = level
        setAccessibilityElement(false)
    }

    func place(at frame: CGRect) {
        if self.frame != frame { setFrame(frame, display: true) }
        if !isVisible { orderFrontRegardless() }
    }

    // Without this AppKit can push borderless windows below the very area we want to fill.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override var canBecomeMain: Bool { false }
    override var canBecomeKey: Bool { false }
}

@MainActor
final class StripWindow: BackdropWindow {
    init(frame: CGRect) {
        super.init(frame: frame, color: .black, level: .init(rawValue: NSWindow.Level.mainMenu.rawValue - 1))
    }
}

@MainActor
final class CornerWindow: BackdropWindow {
    let side: ScreenCorner

    init(side: ScreenCorner, frame: CGRect) {
        self.side = side
        // Stay below even a square-cornered window. No inspecting what is open or
        // tracking window movements. A shape is visible on the bare desktop too.
        super.init(
            frame: frame, color: .clear,
            level: .init(rawValue: NSWindow.Level.normal.rawValue - 1))
        contentView = CornerView(side: side, radius: frame.width)
    }

    private final class CornerView: NSView {
        private let side: ScreenCorner
        override var isFlipped: Bool { true }

        init(side: ScreenCorner, radius: CGFloat) {
            self.side = side
            super.init(frame: CGRect(x: 0, y: 0, width: radius, height: radius))
            autoresizingMask = [.width, .height]
            setAccessibilityElement(false)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override func draw(_ dirtyRect: NSRect) {
            NSColor.clear.setFill()
            bounds.fill(using: .copy)
            side.fill(in: bounds)
        }
    }
}

@MainActor
final class Backdrop: NSObject {
    private(set) var windows: [CGDirectDisplayID: StripWindow] = [:]
    private(set) var corners: [CGDirectDisplayID: [CornerWindow]] = [:]
    private(set) var isEnabled = false
    private var cornerSize = CornerSize.off
    private var scope = DisplayScope.all
    private var roundBottom = false
    private var presentationObservation: NSKeyValueObservation?
    var onLayoutChange: (() -> Void)?

    func setEnabled(
        _ enabled: Bool, cornerSize: CornerSize = .off, scope: DisplayScope = .all, roundBottom: Bool = false
    ) {
        guard
            enabled != isEnabled || self.cornerSize != cornerSize || self.scope != scope
                || self.roundBottom != roundBottom
        else { return }
        let wasEnabled = isEnabled
        isEnabled = enabled
        self.cornerSize = cornerSize
        self.scope = scope
        self.roundBottom = roundBottom
        if enabled {
            if !wasEnabled { observeDisplayChanges() }
            apply(DisplayLayout.current(), cornerSize: cornerSize, scope: scope, roundBottom: roundBottom)
        } else {
            NotificationCenter.default.removeObserver(self)
            NSWorkspace.shared.notificationCenter.removeObserver(self)
            presentationObservation = nil
            NSObject.cancelPreviousPerformRequests(withTarget: self)
            apply([])
        }
    }

    private func observeDisplayChanges() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(displayChanged), name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        for name in [
            NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.screensDidWakeNotification,
            NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification,
        ] {
            NSWorkspace.shared.notificationCenter.addObserver(
                self, selector: #selector(displayChanged), name: name, object: nil
            )
        }
        presentationObservation = NSApp.observe(\.currentSystemPresentationOptions, options: [.old, .new]) {
            [weak self] _, change in
            let flags: NSApplication.PresentationOptions = [.autoHideMenuBar, .hideMenuBar, .fullScreen]
            guard change.oldValue?.intersection(flags) != change.newValue?.intersection(flags) else { return }
            Task { @MainActor in self?.displayChanged(nil) }
        }
    }

    @objc private func displayChanged(_ notification: Notification?) {
        guard isEnabled else { return }
        refresh()
        // A Space transition can send the notification before the final visibleFrame arrives.
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(refresh), object: nil)
        perform(#selector(refresh), with: nil, afterDelay: 0.4, inModes: [.common])
    }

    @objc private func refresh() {
        guard isEnabled else { return }
        let previousCount = windows.count
        apply(DisplayLayout.current(), cornerSize: cornerSize, scope: scope, roundBottom: roundBottom)
        if previousCount != windows.count { onLayoutChange?() }
    }

    func apply(
        _ screens: [DisplayLayout], cornerSize: CornerSize = .off, scope: DisplayScope = .all, roundBottom: Bool = false
    ) {
        var wanted: [CGDirectDisplayID: (strip: CGRect, bottom: CGFloat)] = [:]
        for screen in screens where scope.includes(isBuiltIn: screen.isBuiltIn) {
            if let bar = screen.strip { wanted[screen.id] = (bar, screen.frame.minY) }
        }
        for id in windows.keys where wanted[id] == nil {
            windows.removeValue(forKey: id)?.close()
        }
        for id in corners.keys where cornerSize == .off || wanted[id] == nil {
            corners.removeValue(forKey: id)?.forEach { $0.close() }
        }
        for (id, layout) in wanted {
            if windows[id] == nil { windows[id] = StripWindow(frame: layout.strip) }
            windows[id]?.place(at: layout.strip)
            guard cornerSize != .off else { continue }
            let sides = roundBottom ? ScreenCorner.allCases : ScreenCorner.upper
            var existing = corners[id] ?? []
            while existing.count > sides.count { existing.removeLast().close() }
            for (index, side) in sides.enumerated() {
                let frame = side.frame(under: layout.strip, radius: cornerSize.radius, screenBottom: layout.bottom)
                if index == existing.count { existing.append(CornerWindow(side: side, frame: frame)) }
                existing[index].place(at: frame)
            }
            if existing.count != corners[id]?.count { corners[id] = existing }
        }
    }
}
