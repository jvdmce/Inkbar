import AppKit
import ServiceManagement
import Testing

struct GeometryTests {
    @Test func presentationFlagsRespectIndependentDisplays() {
        let frame = CGRect(x: 0, y: 0, width: 1200, height: 800)
        let work = CGRect(x: 0, y: 0, width: 1200, height: 775)
        let first = DisplayLayout(id: 1, frame: frame, visibleFrame: work)
        let second = DisplayLayout(
            id: 2, frame: frame.offsetBy(dx: 1200, dy: 0),
            visibleFrame: work.offsetBy(dx: 1200, dy: 0))
        let both = [first, second]
        #expect(DisplayLayout.eligible(both, separateSpaces: false, options: []) == [first])
        #expect(DisplayLayout.eligible(both, separateSpaces: true, options: []) == both)
        #expect(DisplayLayout.eligible([first], separateSpaces: true, options: [.autoHideMenuBar]).isEmpty)
        #expect(DisplayLayout.eligible(both, separateSpaces: false, options: [.hideMenuBar]).isEmpty)
        #expect(DisplayLayout.eligible(both, separateSpaces: true, options: [.fullScreen, .autoHideMenuBar]) == both)
        #expect(DisplayLayout.eligible([], separateSpaces: true, options: []).isEmpty)
    }

    @Test(arguments: [22.0, 24.0, 30.0, 32.0, 33.0, 37.0, 38.0, 44.0, 48.0])
    func standardLargeAndNotchedMenuHeights(height: CGFloat) {
        let display = DisplayLayout(
            id: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 982 - height))
        #expect(display.strip == CGRect(x: 0, y: 982 - height, width: 1512, height: height))
    }

    @Test func leftHandMonitorWithSideDock() {
        let display = DisplayLayout(
            id: 2, frame: CGRect(x: -2560, y: -101, width: 2560, height: 1440),
            visibleFrame: CGRect(x: -2484, y: -101, width: 2484, height: 1416))
        #expect(display.strip == CGRect(x: -2560, y: 1315, width: 2560, height: 24))
    }

    @Test func stackedMonitorWithBottomDock() {
        let display = DisplayLayout(
            id: 3, frame: CGRect(x: 200, y: 982, width: 1800, height: 1140),
            visibleFrame: CGRect(x: 200, y: 1107, width: 1800, height: 985))
        #expect(display.strip == CGRect(x: 200, y: 2092, width: 1800, height: 30))
    }

    @Test func fractionalPointsStayAligned() {
        let display = DisplayLayout(
            id: 4, frame: CGRect(x: 800, y: -800, width: 1200, height: 800),
            visibleFrame: CGRect(x: 800, y: -800, width: 1200, height: 775.5))
        #expect(display.strip == CGRect(x: 800, y: -24.5, width: 1200, height: 24.5))
    }

    @Test(arguments: [-5.0, 0, 1, 5, 11.5, 120, 800])
    func hiddenMenuAndInvalidLayoutsAreSkipped(inset: CGFloat) {
        let display = DisplayLayout(
            id: 5, frame: CGRect(x: 0, y: 0, width: 1200, height: 800),
            visibleFrame: CGRect(x: 0, y: 0, width: 1200, height: 800 - inset))
        #expect(display.strip == nil)
    }

    @Test func disjointDisplayDuringHotplugIsIgnored() {
        let display = DisplayLayout(
            id: 6, frame: CGRect(x: 1200, y: 0, width: 1200, height: 800),
            visibleFrame: CGRect(x: 0, y: 0, width: 1200, height: 770))
        #expect(display.strip == nil)
    }
}

@MainActor
private final class FakeLogin: LoginService {
    enum Failure: Error { case unavailable }
    var status = SMAppService.Status.notRegistered
    var registrations = 0
    var removals = 0
    var fail = false

    func register() throws {
        registrations += 1
        if fail { throw Failure.unavailable }
        status = .enabled
    }

    func unregister() throws {
        removals += 1
        if fail { throw Failure.unavailable }
        status = .notRegistered
    }
}

@MainActor
struct PreferencesTests {
    @Test func defaultsOnAndPersistsAcrossInstances() throws {
        let name = "io.github.jvdmce.inkbar.tests." + UUID().uuidString
        let store = try #require(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        let first = Settings(defaults: store)
        #expect(first.enabled)
        first.enabled.toggle()
        #expect(!first.enabled)
        let second = Settings(defaults: store)
        #expect(!second.enabled)
        second.enabled.toggle()
        #expect(first.enabled)
        #expect(store.persistentDomain(forName: name)?.count == 1)
    }

    @Test func openingPreferencesNeverRegistersAndRepeatedActionsAreSafe() throws {
        let service = FakeLogin()
        let login = LoginItem(service: service)
        #expect(login.state == .off)
        #expect(service.registrations == 0)
        try login.setEnabled(false)
        try login.setEnabled(true)
        try login.setEnabled(true)
        #expect(login.state == .on)
        #expect(service.registrations == 1)
        try login.setEnabled(false)
        try login.setEnabled(false)
        #expect(login.state == .off)
        #expect(service.removals == 1)
    }

    @Test func approvalCanBeCancelledWithoutAnotherRegistration() throws {
        let service = FakeLogin()
        service.status = .requiresApproval
        let login = LoginItem(service: service)
        #expect(login.state == .needsApproval)
        try login.setEnabled(true)
        #expect(service.registrations == 0)
        try login.setEnabled(false)
        #expect(service.removals == 1)
        #expect(login.state == .off)
    }

    @Test func registrationFailureDoesNotPretendToSucceed() {
        let service = FakeLogin()
        service.fail = true
        let login = LoginItem(service: service)
        #expect(throws: FakeLogin.Failure.unavailable) { try login.setEnabled(true) }
        #expect(login.state == .off)
        service.status = .enabled
        #expect(throws: FakeLogin.Failure.unavailable) { try login.setEnabled(false) }
        #expect(login.state == .on)
    }
}

@MainActor
@Suite(.serialized)
struct AppKitTests {
    init() { _ = NSApplication.shared }

    @Test func stripIsBlackPassiveAndUnderSystemMenus() {
        let frame = CGRect(x: 0, y: 860, width: 1440, height: 30)
        let window = StripWindow(frame: frame)
        defer { window.close() }
        #expect(window.isOpaque)
        #expect(window.backgroundColor == .black)
        #expect(window.alphaValue == 1)
        #expect(window.ignoresMouseEvents)
        #expect(!window.canBecomeKey)
        #expect(!window.canBecomeMain)
        #expect(!window.hasShadow)
        #expect(window.styleMask == .borderless)
        #expect(window.level.rawValue == NSWindow.Level.mainMenu.rawValue - 1)
        #expect(window.collectionBehavior.contains([.canJoinAllSpaces, .ignoresCycle, .stationary, .fullScreenNone]))
        #expect(!window.collectionBehavior.contains(.fullScreenAuxiliary))
        #expect(window.constrainFrameRect(frame, to: NSScreen.screens.first) == frame)
    }

    @Test func displayReconciliationReusesResizesAndReleasesWindows() throws {
        // Keep the synthetic monitors beyond the actual desktop.
        let x = (NSScreen.screens.map { $0.frame.maxX }.max() ?? 0) + 6000
        let screen = CGRect(x: x, y: 0, width: 1200, height: 800)
        let first = DisplayLayout(id: 100, frame: screen, visibleFrame: screen.insetBy(dx: 0, dy: 30))
        let second = DisplayLayout(
            id: 101, frame: screen.offsetBy(dx: 1200, dy: 0),
            visibleFrame: screen.offsetBy(dx: 1200, dy: 0).insetBy(dx: 0, dy: 25))
        let resized = DisplayLayout(id: 100, frame: screen, visibleFrame: screen.insetBy(dx: 0, dy: 37))
        let backdrop = Backdrop()
        defer { backdrop.apply([]) }
        backdrop.apply([first, second])
        let original = try #require(backdrop.windows[100])
        let other = try #require(backdrop.windows[101])
        #expect(backdrop.windows.count == 2)
        for _ in 0..<100 { backdrop.apply([second, first]) }
        #expect(backdrop.windows[100] === original)
        #expect(backdrop.windows[101] === other)
        backdrop.apply([resized])
        #expect(backdrop.windows.count == 1)
        #expect(backdrop.windows[100] === original)
        #expect(original.frame == resized.strip)
        #expect(!other.isVisible)
        backdrop.apply([DisplayLayout(id: 100, frame: screen, visibleFrame: screen)])
        #expect(!original.isVisible)
        #expect(backdrop.windows.isEmpty)
    }

    @Test func statusIconsStayTemplateAndDoNotShift() {
        let on = InkMark.image(enabled: true), off = InkMark.image(enabled: false)
        #expect(on.isTemplate && off.isTemplate)
        #expect(on.size == off.size)
        #expect(on.tiffRepresentation != off.tiffRepresentation)
    }

    @Test func mainControlAndPreviewHaveTheSameEffect() {
        let service = FakeLogin()
        var toggles = 0
        let controls = Controls(login: LoginItem(service: service), toggle: { toggles += 1 }, quit: {})
        controls.update(enabled: true, activeDisplays: 1, reducedTransparency: false)
        #expect(controls.blackSwitch.state == .on)
        #expect(controls.preview.isBlack)
        #expect(controls.loginSwitch.state == .off)
        #expect(controls.loginNote.isHidden)
        #expect(controls.hint.stringValue.contains("Option"))
        controls.preview.performClick(nil)
        #expect(toggles == 1)
        controls.update(enabled: false, activeDisplays: 0, reducedTransparency: false)
        #expect(controls.blackSwitch.state == .off)
        #expect(!controls.preview.isBlack)
        controls.blackSwitch.sendAction(controls.blackSwitch.action, to: controls.blackSwitch.target)
        #expect(toggles == 2)
        #expect(service.registrations == 0)
        #expect(service.removals == 0)
    }

    @Test func loginFailureRollsBackAndExpandsOnlyWhenNeeded() {
        let service = FakeLogin()
        let controls = Controls(login: LoginItem(service: service), toggle: {}, quit: {})
        controls.update(enabled: true, activeDisplays: 1, reducedTransparency: false)
        let size = controls.preferredContentSize
        service.fail = true
        controls.loginSwitch.state = .on
        controls.loginSwitch.sendAction(controls.loginSwitch.action, to: controls.loginSwitch.target)
        #expect(controls.loginSwitch.state == .off)
        #expect(!controls.loginNote.isHidden)
        #expect(controls.preferredContentSize.height > size.height)
        #expect(controls.preferredContentSize.width == size.width)
        service.status = .requiresApproval
        controls.updateLogin()
        #expect(controls.loginNote.title.contains("Allow"))
        service.status = .enabled
        controls.updateLogin()
        #expect(controls.loginSwitch.state == .on)
        #expect(controls.loginNote.isHidden)
        #expect(controls.preferredContentSize == size)
    }

    @Test func hiddenAndReducedTransparencyHintsAreContextual() {
        let controls = Controls(login: LoginItem(service: FakeLogin()), toggle: {}, quit: {})
        controls.update(enabled: true, activeDisplays: 0, reducedTransparency: false)
        #expect(controls.hint.stringValue.contains("hidden"))
        controls.update(enabled: true, activeDisplays: 1, reducedTransparency: true)
        #expect(controls.hint.stringValue.contains("Transparency"))
        controls.update(enabled: false, activeDisplays: 0, reducedTransparency: true)
        #expect(controls.hint.stringValue.contains("Option"))
    }

    @Test func missingLoginServiceShowsGuidanceOnlyAfterAnAttempt() {
        let service = FakeLogin()
        service.status = .notFound
        let controls = Controls(login: LoginItem(service: service), toggle: {}, quit: {})
        controls.update(enabled: true, activeDisplays: 1, reducedTransparency: false)
        #expect(controls.loginNote.isHidden)
        controls.updateLogin(requested: true)
        #expect(!controls.loginNote.isHidden)
        #expect(controls.loginNote.title.contains("Add Inkbar"))
    }
}

@MainActor
@Suite(.serialized)
struct PanelTests {
    init() { _ = NSApplication.shared }

    @Test func restoredIconRejectsPlaceholderAndUnsettledFrames() {
        let display = CGRect(x: 0, y: 0, width: 3008, height: 1692)
        let visible = CGRect(x: 0, y: 0, width: 3008, height: 1662)
        for frame in [
            CGRect.zero,
            CGRect(x: 0, y: 0, width: 38, height: 0),
            CGRect(x: 0, y: 0, width: 38, height: 30),
            CGRect(x: 0, y: -30, width: 38, height: 30),
            CGRect(x: 0, y: 1662, width: 38, height: 30),
            CGRect(x: 2468, y: 0, width: 38, height: 30),
            CGRect(x: 2468, y: 1632, width: 38, height: 30),
            CGRect(x: 2468, y: 1662, width: 0, height: 30),
            CGRect(x: 2468, y: 1692, width: 38, height: 30),
            CGRect(x: 3100, y: 1662, width: 38, height: 30),
            CGRect(x: 2323, y: 1244, width: 328, height: 412),
        ] {
            #expect(!ControlPanel.isMenuBarFrame(frame, on: display, visible: visible))
        }
        let anchor = CGRect(x: 2468, y: 1662, width: 38, height: 30)
        let panel = CGSize(width: 328, height: 412)
        #expect(ControlPanel.isMenuBarFrame(anchor, on: display, visible: visible))
        #expect(ControlPanel.origin(for: panel, anchor: anchor, in: visible) == CGPoint(x: 2323, y: 1244))
        #expect(ControlPanel.origin(for: panel, anchor: nil, in: visible) == CGPoint(x: 1340, y: 1244))
    }

    @Test func menuPlacementSupportsStackedNotchedAndAutoHiddenDisplays() {
        let display = CGRect(x: -1512, y: -982, width: 1512, height: 982)
        let visible = CGRect(x: -1512, y: -900, width: 1512, height: 863)
        let anchor = CGRect(x: -400, y: -37, width: 38, height: 37)
        let panel = CGSize(width: 328, height: 412)
        #expect(ControlPanel.isMenuBarFrame(anchor, on: display, visible: visible))
        #expect(ControlPanel.isMenuBarFrame(anchor, on: display, visible: display))
        #expect(ControlPanel.origin(for: panel, anchor: anchor, in: visible) == CGPoint(x: -545, y: -455))
        #expect(ControlPanel.origin(for: panel, anchor: anchor, in: display) == CGPoint(x: -545, y: -455))
        let above = display.offsetBy(dx: 120, dy: 2100)
        #expect(!ControlPanel.isMenuBarFrame(anchor, on: above, visible: above))
        let moved = anchor.offsetBy(dx: 120, dy: 2100)
        #expect(ControlPanel.isMenuBarFrame(moved, on: above, visible: above))
    }

    @Test func panelStaysOnTheClickedDisplayAtBothEdges() {
        let size = CGSize(width: 328, height: 266)
        let visible = CGRect(x: -1920, y: -200, width: 1920, height: 1050)
        let left = CGRect(x: -1920, y: 850, width: 30, height: 30)
        let right = CGRect(x: -30, y: 850, width: 30, height: 30)
        #expect(ControlPanel.origin(for: size, anchor: left, in: visible) == CGPoint(x: -1914, y: 578))
        #expect(ControlPanel.origin(for: size, anchor: right, in: visible) == CGPoint(x: -334, y: 578))
        #expect(ControlPanel.origin(for: size, anchor: nil, in: visible) == CGPoint(x: -1124, y: 578))
    }

    @Test func panelShowsControlsWithoutOpeningAnotherWindowAndClosesOnEscape() {
        let service = FakeLogin()
        let controls = Controls(login: LoginItem(service: service), toggle: {}, quit: {})
        controls.update(enabled: true, activeDisplays: 1, reducedTransparency: false)
        let panel = ControlPanel(controls: controls)
        defer { panel.close() }
        #expect(panel.canBecomeKey && !panel.canBecomeMain)
        #expect(panel.styleMask.contains(.nonactivatingPanel))
        #expect(panel.frame.size == controls.preferredContentSize)
        #expect(controls.view.window === panel)
        #expect(controls.view.bounds.contains(controls.blackSwitch.frame))
        #expect(controls.view.bounds.contains(controls.loginSwitch.frame))
        #expect(controls.blackSwitch.accessibilityLabel() == "Black menu bar")
        #expect(controls.loginSwitch.accessibilityLabel() == "Open at Login")
        var dismissed = false
        panel.onDismiss = { dismissed = $0 == .escape }
        panel.cancelOperation(nil)
        #expect(dismissed)
    }

    @Test func changingLoginDetailsKeepsPanelTopAndButtonsInBounds() {
        let service = FakeLogin()
        let controls = Controls(login: LoginItem(service: service), toggle: {}, quit: {})
        controls.update(enabled: true, activeDisplays: 1, reducedTransparency: false)
        let panel = ControlPanel(controls: controls)
        defer { panel.close() }
        panel.setFrameOrigin(NSPoint(x: 240, y: 350))
        let initial = panel.frame
        for state: SMAppService.Status in [.requiresApproval, .enabled, .requiresApproval, .notRegistered] {
            service.status = state
            controls.updateLogin()
            panel.contentView?.layoutSubtreeIfNeeded()
            #expect(panel.frame.maxY == initial.maxY)
            #expect(panel.frame.width == initial.width)
            #expect(panel.frame.height == controls.preferredContentSize.height)
            #expect((panel.frame.height > initial.height) == (state == .requiresApproval))
            #expect(panel.frame.size == controls.view.frame.size)
        }
    }

    @Test func quitButtonUsesTheAppQuitShortcut() throws {
        var requests = 0
        let controls = Controls(login: LoginItem(service: FakeLogin()), toggle: {}, quit: { requests += 1 })
        let quit = try #require(
            controls.view.subviews.compactMap { $0 as? NSButton }.first { $0.title == "Quit Inkbar" })
        #expect(quit.keyEquivalent == "q")
        #expect(quit.keyEquivalentModifierMask == .command)
        quit.performClick(nil)
        #expect(requests == 1)
    }
}

struct StatusPressTests {
    @Test func aSecondPressClosesAndAThirdReopens() {
        var press = StatusPress()
        #expect(press.action(panelOpen: false, option: false) == .open)
        #expect(press.action(panelOpen: true, option: false) == .close)
        #expect(press.action(panelOpen: false, option: false) == .open)
    }

    @Test func resigningBeforePressDoesNotReopenThePanel() {
        let start = ContinuousClock.now
        var press = StatusPress()
        press.lostFocus(now: start)
        #expect(press.action(panelOpen: false, option: false, now: start + .milliseconds(20)) == .close)
        #expect(press.action(panelOpen: false, option: false, now: start + .milliseconds(50)) == .open)
    }

    @Test func aReopenMessageFromTheSamePressCannotUndoDismissal() {
        let start = ContinuousClock.now
        var press = StatusPress()
        #expect(press.shouldHandleReopen(now: start))
        #expect(press.action(panelOpen: true, option: false, now: start) == .close)
        #expect(!press.shouldHandleReopen(now: start + .milliseconds(50)))
        #expect(press.shouldHandleReopen(now: start + .milliseconds(310)))
    }

    @Test func noFollowUpEventLeavesTheNextClickUsable() {
        let start = ContinuousClock.now
        var press = StatusPress()
        press.lostFocus(now: start)
        #expect(press.action(panelOpen: false, option: false, now: start + .seconds(1)) == .open)
    }

    @Test func optionClickTogglesWithoutOpeningAPanel() {
        var press = StatusPress()
        #expect(press.action(panelOpen: false, option: true) == .toggleBar)
        #expect(press.action(panelOpen: true, option: true) == .toggleBar)
        press.lostFocus()
        #expect(press.action(panelOpen: false, option: true) == .toggleBar)
        #expect(press.action(panelOpen: false, option: false) == .open)
    }
}

@MainActor
@Suite(.serialized)
struct CornerTests {
    init() { _ = NSApplication.shared }

    @Test func curvesFollowTheTopEdgesOfBothDisplays() throws {
        let start = (NSScreen.screens.map { $0.frame.maxX }.max() ?? 0) + 6000
        let box = CGRect(x: start, y: -700, width: 1400, height: 900)
        let a = DisplayLayout(id: 1, frame: box, visibleFrame: box.insetBy(dx: 0, dy: 30))
        let stacked = box.offsetBy(dx: 280, dy: 900)
        let b = DisplayLayout(id: 2, frame: stacked, visibleFrame: stacked.insetBy(dx: 0, dy: 37))
        let backdrop = Backdrop()
        defer { backdrop.apply([]) }
        backdrop.apply([a, b])
        #expect(backdrop.corners.isEmpty)
        let strip = try #require(backdrop.windows[1])
        backdrop.apply([a, b], cornerSize: .medium)
        #expect(backdrop.corners.count == 2)
        for screen in [a, b] {
            let pair = try #require(backdrop.corners[screen.id])
            #expect(pair.count == 2)
            for corner in pair {
                #expect(corner.frame.maxY == screen.visibleFrame.maxY)
                #expect(corner.frame.width == 16 && corner.frame.height == 16)
                #expect(corner.level.rawValue < NSWindow.Level.normal.rawValue)
                #expect(!corner.isOpaque && !corner.hasShadow)
                #expect(corner.ignoresMouseEvents && !corner.canBecomeKey && !corner.canBecomeMain)
                #expect(corner.collectionBehavior.contains([.canJoinAllSpaces, .ignoresCycle, .fullScreenNone]))
                if corner.side.isLeft { #expect(corner.frame.minX == screen.frame.minX) }
                if !corner.side.isLeft { #expect(corner.frame.maxX == screen.frame.maxX) }
            }
        }
        let before = try #require(backdrop.corners[a.id])
        let removed = try #require(backdrop.corners[b.id])
        let resized = DisplayLayout(id: a.id, frame: box, visibleFrame: box.insetBy(dx: 0, dy: 25))
        for _ in 0..<100 { backdrop.apply([resized], cornerSize: .medium) }
        #expect(removed.allSatisfy { !$0.isVisible })
        #expect(backdrop.corners[a.id]?.first === before.first)
        #expect(before.allSatisfy { $0.frame.maxY == resized.visibleFrame.maxY })
        #expect(backdrop.windows[a.id] === strip)
        backdrop.apply([resized], cornerSize: .off)
        #expect(before.allSatisfy { !$0.isVisible })
        #expect(backdrop.corners.isEmpty)
        #expect(backdrop.windows[a.id] === strip)
        backdrop.apply([resized], cornerSize: .medium)
        backdrop.apply([DisplayLayout(id: resized.id, frame: box, visibleFrame: box)], cornerSize: .medium)
        #expect(backdrop.corners.isEmpty && backdrop.windows.isEmpty)
    }

    @Test func curvedWindowsAreMirroredAndMostPixelsStayClear() throws {
        let bar = CGRect(x: 0, y: 1200, width: 1200, height: 30)
        let windows = ScreenCorner.allCases.map {
            CornerWindow(side: $0, frame: $0.frame(under: bar, radius: CornerSize.medium.radius, screenBottom: 0))
        }
        defer { windows.forEach { $0.close() } }
        let images = try windows.map { window in
            let view = try #require(window.contentView)
            let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: image)
            return image
        }
        let w = images[0].pixelsWide
        let h = images[0].pixelsHigh
        var filled = 0
        var mismatch = 0
        for y in 0..<h {
            for x in 0..<w {
                let left = try #require(images[0].colorAt(x: x, y: y))
                let right = try #require(images[1].colorAt(x: w - x - 1, y: y))
                let lowerLeft = try #require(images[2].colorAt(x: x, y: h - 1 - y))
                let lowerRight = try #require(images[3].colorAt(x: w - x - 1, y: h - 1 - y))
                if [right, lowerLeft, lowerRight].contains(where: {
                    abs(left.alphaComponent - $0.alphaComponent) > 0.02
                }) {
                    mismatch += 1
                }
                if left.alphaComponent > 0.98 { filled += 1 }
            }
        }
        #expect(mismatch == 0)
        #expect(filled > w * h / 8 && filled < w * h / 4)
        #expect(images[0].colorAt(x: 0, y: 0)?.alphaComponent == 1)
        #expect(images[0].colorAt(x: 0, y: h - 1)!.alphaComponent < 0.2)
        #expect(images[1].colorAt(x: w - 1, y: 0)?.alphaComponent == 1)
        #expect(images[1].colorAt(x: 0, y: h - 1)?.alphaComponent == 0)
    }

    @Test func appearanceResetTouchesOnlyInkbarChoices() throws {
        let name = "io.github.jvdmce.inkbar.tests." + UUID().uuidString
        let store = try #require(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        let settings = Settings(defaults: store)
        #expect(
            settings.enabled && settings.cornerSize == .off && settings.displayScope == .all && !settings.iconHidden)
        store.set("untouched", forKey: "unrelated")
        settings.cornerSize = .large
        settings.roundBottom = true
        settings.displayScope = .external
        settings.iconHidden = true
        settings.enabled = false
        let restored = Settings(defaults: store)
        #expect(
            !restored.enabled && restored.cornerSize == .large && restored.displayScope == .external
                && restored.iconHidden)
        #expect(store.persistentDomain(forName: name)?.count == 6)
        #expect(restored.roundBottom)
        restored.resetAppearance()
        #expect(!settings.roundBottom)
        #expect(
            settings.enabled && settings.cornerSize == .off && settings.displayScope == .all && !settings.iconHidden)
        #expect(store.persistentDomain(forName: name)?.count == 1)
        #expect(store.string(forKey: "unrelated") == "untouched")
    }

    @Test func previewFollowsCornersAndDisablingDoesNotForgetTheChoice() {
        var received: CornerSize?
        let controls = Controls(
            login: LoginItem(service: FakeLogin()), toggle: {}, changeCorners: { received = $0 }, quit: {})
        controls.update(enabled: true, activeDisplays: 1, reducedTransparency: false)
        #expect(controls.preview.cornerSize == .off && controls.cornerPicker.selectedSegment == 0)
        controls.cornerPicker.selectedSegment = CornerSize.medium.rawValue
        controls.cornerPicker.sendAction(controls.cornerPicker.action, to: controls.cornerPicker.target)
        #expect(received == .medium)
        controls.update(enabled: true, activeDisplays: 1, reducedTransparency: false, cornerSize: .medium)
        #expect(controls.preview.cornerSize == .medium)
        controls.update(enabled: false, activeDisplays: 0, reducedTransparency: false, cornerSize: .medium)
        #expect(
            controls.preview.cornerSize == .off && !controls.cornerPicker.isEnabled
                && controls.cornerPicker.selectedSegment == CornerSize.medium.rawValue)
        controls.update(enabled: true, activeDisplays: 2, reducedTransparency: false, cornerSize: .medium)
        #expect(controls.cornerPicker.isEnabled && controls.preview.cornerSize == .medium)
    }

    @Test func privacyAndResetStayInThePanelAndLeaveLoginAlone() throws {
        let service = FakeLogin()
        service.status = .enabled
        var reset = false
        let controls = Controls(login: LoginItem(service: service), toggle: {}, reset: { reset = true }, quit: {})
        controls.update(enabled: true, activeDisplays: 1, reducedTransparency: false)
        let initialSize = controls.preferredContentSize
        let privacy = try #require(
            controls.view.subviews.compactMap { $0 as? NSButton }.first { $0.title == "Privacy" })
        privacy.performClick(nil)
        #expect(privacy.title == "Back" && controls.preview.isHiddenOrHasHiddenAncestor)
        let textPanel = try #require(controls.view.subviews.compactMap { $0 as? NSStackView }.first)
        controls.view.layoutSubtreeIfNeeded()
        #expect(controls.view.bounds.contains(textPanel.frame))
        let resetButton = try #require(textPanel.arrangedSubviews.compactMap { $0 as? NSButton }.first)
        resetButton.performClick(nil)
        #expect(reset && privacy.title == "Privacy")
        #expect(!controls.preview.isHiddenOrHasHiddenAncestor)
        #expect(controls.preferredContentSize == initialSize)
        #expect(service.status == .enabled && service.registrations == 0 && service.removals == 0)
    }
}

@MainActor
@Suite(.serialized)
struct DisplayChoiceTests {
    init() { _ = NSApplication.shared }

    @Test func selectionSeparatesLaptopAndExternalDisplaysWithoutRetainingIdentifiers() throws {
        let start = (NSScreen.screens.map { $0.frame.maxX }.max() ?? 0) + 6000
        let box = CGRect(x: start, y: 0, width: 1400, height: 900)
        let builtIn = DisplayLayout(id: 1, frame: box, visibleFrame: box.insetBy(dx: 0, dy: 37), isBuiltIn: true)
        let external = DisplayLayout(
            id: 2, frame: box.offsetBy(dx: 1400, dy: 0),
            visibleFrame: box.offsetBy(dx: 1400, dy: 0).insetBy(dx: 0, dy: 30))
        let second = DisplayLayout(
            id: 3, frame: box.offsetBy(dx: 2800, dy: 0),
            visibleFrame: box.offsetBy(dx: 2800, dy: 0).insetBy(dx: 0, dy: 24))
        let all = [builtIn, external, second]
        let backdrop = Backdrop()
        defer { backdrop.apply([]) }
        backdrop.apply(all, cornerSize: .medium)
        #expect(backdrop.windows.count == 3 && backdrop.corners.count == 3)
        let original = try #require(backdrop.windows[2])
        backdrop.apply(all, cornerSize: .large, scope: .external)
        #expect(backdrop.windows[2] === original && backdrop.windows.count == 2)
        #expect(backdrop.windows[1] == nil && backdrop.corners[1] == nil)
        #expect(backdrop.corners[2]?.first?.frame.height == 24)
        backdrop.apply([builtIn], cornerSize: .large, scope: .external)
        #expect(backdrop.windows.isEmpty && backdrop.corners.isEmpty)
        backdrop.apply(all, cornerSize: .small, scope: .builtIn)
        #expect(backdrop.windows.count == 1 && backdrop.windows[1] != nil)
        #expect(backdrop.corners.count == 1 && backdrop.corners[1]?.first?.frame.height == 10)
        backdrop.apply([external, second], cornerSize: .small, scope: .builtIn)
        #expect(backdrop.windows.isEmpty && backdrop.corners.isEmpty)
    }

    @Test(arguments: CornerSize.allCases)
    func selectableCornerSizesAreBoundedAndAligned(size: CornerSize) {
        let strip = CGRect(x: -3008, y: 1050, width: 3008, height: 30)
        let left = ScreenCorner.topLeft.frame(under: strip, radius: size.radius, screenBottom: 0)
        let right = ScreenCorner.topRight.frame(under: strip, radius: size.radius, screenBottom: 0)
        #expect(left.maxY == strip.minY && right.maxY == strip.minY)
        #expect(left.minX == strip.minX && right.maxX == strip.maxX)
        #expect(left.width == size.radius && right.height == size.radius)
        #expect(size.radius <= 24)
    }

    @Test func corruptOrUnknownPreferencesFallBackSafely() throws {
        let name = "io.github.jvdmce.inkbar.tests." + UUID().uuidString
        let store = try #require(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        store.set(-12, forKey: "displayScope")
        store.set(80000, forKey: "cornerSize")
        store.set(false, forKey: "blackMenuBar")
        let settings = Settings(defaults: store)
        #expect(!settings.enabled)
        #expect(settings.cornerSize == .off)
        #expect(settings.displayScope == .all)
        #expect(!settings.iconHidden)
    }

    @Test func displayAndIconControlsDeliverOnlyTheirOwnActions() {
        var scope = DisplayScope.all
        var hides = 0
        let login = FakeLogin()
        let controls = Controls(
            login: LoginItem(service: login), toggle: {}, changeDisplays: { scope = $0 }, hideIcon: { hides += 1 },
            quit: {})
        controls.update(
            enabled: true, activeDisplays: 0, reducedTransparency: false, cornerSize: .medium, displayScope: .builtIn)
        #expect(controls.hint.stringValue.contains("built-in"))
        #expect(controls.displayPicker.selectedSegment == DisplayScope.builtIn.rawValue)
        controls.displayPicker.selectedSegment = DisplayScope.external.rawValue
        controls.displayPicker.sendAction(controls.displayPicker.action, to: controls.displayPicker.target)
        #expect(scope == .external && hides == 0)
        controls.update(enabled: true, activeDisplays: 0, reducedTransparency: false, displayScope: .external)
        #expect(controls.hint.stringValue.contains("external"))
        controls.iconSwitch.state = .off
        controls.iconSwitch.sendAction(controls.iconSwitch.action, to: controls.iconSwitch.target)
        #expect(hides == 1)
        #expect(login.registrations == 0 && login.removals == 0)
    }

    @Test func distinguishesOwnLoginEventFromManualLaunch() {
        let event = NSAppleEventDescriptor(
            eventClass: kCoreEventClass, eventID: kAEOpenApplication,
            targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID))
        #expect(!AppDelegate.loginLaunch(nil))
        #expect(!AppDelegate.loginLaunch(event))
        event.setParam(NSAppleEventDescriptor(enumCode: keyAELaunchedAsLogInItem), forKeyword: keyAEPropData)
        #expect(AppDelegate.loginLaunch(event))
    }

    @Test func closingThePanelReleasesItsViewController() {
        weak var ref: Controls?
        weak var window: ControlPanel?
        autoreleasepool {
            let controls = Controls(login: LoginItem(service: FakeLogin()), toggle: {}, quit: {})
            let panel = ControlPanel(controls: controls)
            ref = controls
            window = panel
            panel.close()
        }
        #expect(window == nil)
        // AppKit releases the content controller when the pending display transaction drains.
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        #expect(ref == nil)
    }
}

@MainActor
@Suite(.serialized)
struct LowerCornerTests {
    init() { _ = NSApplication.shared }

    @Test func bottomCornersStayAtThePhysicalEdgeWithADock() {
        let start = (NSScreen.screens.map { $0.frame.maxX }.max() ?? 0) + 6000
        let box = CGRect(x: start, y: -1200, width: 1600, height: 1200)
        let usable = CGRect(x: start, y: -1100, width: 1600, height: 1070)
        let screen = DisplayLayout(id: 9, frame: box, visibleFrame: usable)
        let backdrop = Backdrop()
        defer { backdrop.apply([]) }
        backdrop.apply([screen], cornerSize: .medium)
        let first = backdrop.corners[9]?.first
        backdrop.apply([screen], cornerSize: .medium, roundBottom: true)
        #expect(backdrop.corners[9]?.count == 4)
        #expect(backdrop.corners[9]?.first === first)
        let lower = backdrop.corners[9]?.filter { $0.side.isBottom } ?? []
        #expect(lower.count == 2)
        #expect(lower.allSatisfy { $0.frame.minY == box.minY })
        #expect(lower.first?.frame.minX == box.minX && lower.last?.frame.maxX == box.maxX)
        let moved = DisplayLayout(
            id: 9, frame: box.offsetBy(dx: 4, dy: 105), visibleFrame: usable.offsetBy(dx: 4, dy: 105))
        backdrop.apply([moved], cornerSize: .small, roundBottom: true)
        #expect(lower.allSatisfy { $0.frame.minY == moved.frame.minY && $0.frame.height == 10 })
        backdrop.apply([moved], cornerSize: .medium, roundBottom: false)
        #expect(lower.allSatisfy { !$0.isVisible })
        #expect(backdrop.corners[9]?.count == 2)
        #expect(backdrop.corners[9]?.first === first)
        backdrop.apply([moved], cornerSize: .off, roundBottom: true)
        #expect(backdrop.corners.isEmpty)
    }

    @Test func bottomChoiceNeedsASizeAndFollowsTheMasterSwitch() {
        var received = false
        let controls = Controls(
            login: LoginItem(service: FakeLogin()), toggle: {}, changeBottom: { received = $0 }, quit: {})
        controls.update(enabled: true, activeDisplays: 1, reducedTransparency: false)
        #expect(!controls.bottomSwitch.isEnabled && controls.bottomSwitch.state == .off)
        controls.update(enabled: true, activeDisplays: 1, reducedTransparency: false, cornerSize: .medium)
        #expect(controls.bottomSwitch.isEnabled)
        controls.bottomSwitch.state = .on
        controls.bottomSwitch.sendAction(controls.bottomSwitch.action, to: controls.bottomSwitch.target)
        #expect(received)
        controls.update(
            enabled: true, activeDisplays: 1, reducedTransparency: false, cornerSize: .medium, roundBottom: true)
        #expect(controls.preview.roundBottom && controls.bottomSwitch.state == .on)
        controls.update(
            enabled: false, activeDisplays: 0, reducedTransparency: false, cornerSize: .medium, roundBottom: true)
        #expect(!controls.bottomSwitch.isEnabled && !controls.preview.isBlack)
    }
}
