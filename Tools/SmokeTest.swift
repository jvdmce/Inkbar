// Local integration test. Built under its own bundle identifier and separate sandbox.
// Uses the same delegate as Inkbar and reads only this process's windows.
import AppKit

@main
enum SmokeTest {
    @MainActor static func main() {
        let app = NSApplication.shared
        guard Bundle.main.bundleIdentifier == "io.github.jvdmce.inkbar.smoketest" else {
            fail("This test must use its own sandbox")
        }
        Settings().resetAppearance()
        let delegate = AppDelegate()
        app.delegate = delegate
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            guard app.activationPolicy() == .accessory else { fail("Unexpected Dock icon") }
            let initial = DisplayLayout.current().compactMap(\.strip)
            let strips = visibleStrips()
            check(strips.count == initial.count, "Unexpected number of display strips")
            for window in strips {
                check(initial.contains(window.frame), "Strip extends outside the menu")
                check(
                    window.ignoresMouseEvents && !window.canBecomeKey && !window.canBecomeMain,
                    "Strip can intercept input")
                check(window.level.rawValue == NSWindow.Level.mainMenu.rawValue - 1, "Wrong stacking order")
                check(
                    window.isOpaque && window.backgroundColor == .black && window.alphaValue == 1,
                    "Unexpected color or opacity")
            }
            print("Verified strip count \(strips.count) for display count \(NSScreen.screens.count).")
            check(!app.windows.contains { $0 is ControlPanel }, "Controls loaded at startup")
            delegate.statusButton?.performClick(nil)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.62) {
            guard let first = app.keyWindow as? ControlPanel else { fail("First activation did not open") }
            delegate.statusButton?.performClick(nil)
            check(!first.isVisible, "A second activation left the panel open")
            check(
                visibleStrips().count == DisplayLayout.current().compactMap(\.strip).count,
                "Closing the panel changed the black bar")
            delegate.statusButton?.performClick(nil)
            check(visiblePanels().count == 1, "Third activation did not reopen exactly one panel")
            delegate.statusButton?.performClick(nil)
            check(visiblePanels().isEmpty, "Fourth activation did not close the panel")
            print("Native status button open, close, reopen and close passed.")
            _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: true)
            check(visiblePanels().isEmpty, "A duplicate activation reopened the panel")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.33) {
            _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: true)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.48) {
            guard let panel = app.keyWindow as? ControlPanel else { fail("Panel did not take keyboard focus") }
            check(panel.isVisible, "The controls closed during reopen")
            check(panel.controls.view.bounds.size == panel.frame.size, "Controls do not fit")
            check(panel.controls.preview.isBlack && panel.controls.blackSwitch.state == .on, "Default is off")
            check(visibleCorners().isEmpty, "Optional corners must default off")
            let corner = panel.controls.cornerPicker
            corner.selectedSegment = CornerSize.medium.rawValue
            corner.sendAction(corner.action, to: corner.target)
            check(
                panel.controls.preview.cornerSize == .medium && Settings().cornerSize == .medium,
                "Corner preference not saved")
            check(visibleCorners().count == 2 * visibleStrips().count, "Missing corner windows")
            for window in visibleCorners() {
                check(
                    window.ignoresMouseEvents && window.level.rawValue < NSWindow.Level.normal.rawValue,
                    "Corner can cover or intercept an app window")
            }
            panel.controls.preview.performClick(nil)
            check(visibleStrips().isEmpty, "A strip remained when disabled")
            check(visibleCorners().isEmpty && !corner.isEnabled, "Corners survived main switch off")
            check(!panel.controls.preview.isBlack && panel.controls.blackSwitch.state == .off, "Panel out of sync")
            NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: app)
            check(visibleStrips().isEmpty, "An event re-enabled a disabled strip")
            print("Reopen, keyboard focus, preview and off state passed.")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.77) {
            guard let panel = app.keyWindow as? ControlPanel else { fail("Lost the panel after the first switch") }
            let control = panel.controls.blackSwitch
            control.state = .on
            control.sendAction(control.action, to: control.target)
            check(panel.controls.preview.isBlack && control.state == .on, "Switch did not enable the strip")
            let expected = DisplayLayout.current().compactMap(\.strip)
            check(visibleStrips().count == expected.count, "Re-enabled strip count differs")
            for _ in 0..<20 {
                NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: app)
            }
            check(visibleStrips().count == expected.count, "Duplicate windows after repeated notifications")
            check(visibleCorners().count == 2 * expected.count, "Corner count changed on refresh")
            for selection in [DisplayScope.builtIn, .external, .all] {
                let picker = panel.controls.displayPicker
                picker.selectedSegment = selection.rawValue
                picker.sendAction(picker.action, to: picker.target)
                let count = DisplayLayout.current().filter {
                    selection.includes(isBuiltIn: $0.isBuiltIn) && $0.strip != nil
                }.count
                check(Settings().displayScope == selection, "Display setting was not saved")
                check(visibleStrips().count == count && visibleCorners().count == 2 * count, "Wrong selected displays")
            }
            for size in [CornerSize.small, .large, .medium] {
                let picker = panel.controls.cornerPicker
                picker.selectedSegment = size.rawValue
                picker.sendAction(picker.action, to: picker.target)
                check(visibleCorners().count == 2 * expected.count, "Changing size duplicated corner windows")
                check(
                    visibleCorners().allSatisfy {
                        $0.frame.width == size.radius && $0.contentView?.bounds.width == size.radius
                    }, "Wrong corner size")
            }
            let bottom = panel.controls.bottomSwitch
            bottom.state = .on
            bottom.sendAction(bottom.action, to: bottom.target)
            check(Settings().roundBottom && panel.controls.preview.roundBottom, "Bottom setting not applied")
            check(visibleCorners().count == 4 * expected.count, "Expected four corners per active display")
            guard
                let privacy = panel.controls.view.subviews.compactMap({ $0 as? NSButton }).first(where: {
                    $0.title == "Privacy"
                })
            else {
                fail("No privacy button")
            }
            privacy.performClick(nil)
            let disclosure = panel.controls.view.subviews.compactMap { $0 as? NSStackView }.first
            guard let reset = disclosure?.arrangedSubviews.compactMap({ $0 as? NSButton }).first else {
                fail("Missing reset")
            }
            reset.performClick(nil)
            check(visibleCorners().isEmpty && Settings().cornerSize == .off && Settings().enabled, "Reset failed")
            check(privacy.title == "Privacy", "Reset left stale details onscreen")
            panel.cancelOperation(nil)
            check(!panel.isVisible, "Escape did not dismiss the panel")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.45) {
            let expected = DisplayLayout.current().compactMap(\.strip)
            check(visibleStrips().count == expected.count, "Delayed layout changed the strip count")
            check(
                app.windows.compactMap { $0 as? ControlPanel }.filter(\.isVisible).isEmpty,
                "A spare control panel is visible")
            print("Switch, display events, dismissal and delayed reconciliation passed.")
            delegate.activateStatusItem(option: true)
            check(visibleStrips().isEmpty && visiblePanels().isEmpty, "Option-click did not disable quietly")
            delegate.activateStatusItem(option: true)
            check(visibleStrips().count == expected.count && visiblePanels().isEmpty, "Option-click did not restore")
            print("Corners, privacy, reset and quick toggle passed.")
            delegate.statusButton?.performClick(nil)
            guard let panel = visiblePanels().first else { fail("Icon options did not open") }
            let icon = panel.controls.iconSwitch
            icon.state = .off
            icon.sendAction(icon.action, to: icon.target)
            check(!delegate.isIconVisible && Settings().iconHidden, "Icon was not hidden")
            check(
                visiblePanels().isEmpty && visibleStrips().count == expected.count, "Hiding the icon changed the effect"
            )
            _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: true)
            check(delegate.isIconVisible && !Settings().iconHidden, "Reopen did not restore the icon")
            check(visiblePanels().isEmpty, "Panel appeared before the icon was placed")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.05) {
            guard visiblePanels().count == 1, let panel = visiblePanels().first, let screen = panel.screen else {
                fail("Reopen did not restore the controls")
            }
            let frame = panel.frame
            let visible = screen.visibleFrame
            let bar = ControlPanel.statusWindow(for: delegate.statusButton)
            let top = min(visible.maxY, bar?.frame.minY ?? visible.maxY)
            check(abs(frame.maxY - (top - 6)) <= 1, "Reopened panel is not below the menu bar")
            if let bar {
                check(bar.screen == screen, "Panel opened on another display")
                let center = min(
                    max(bar.frame.midX, visible.minX + 6 + frame.width / 2),
                    visible.maxX - 6 - frame.width / 2)
                check(abs(frame.midX - center) <= 1, "Panel missed the restored icon")
            } else {
                check(abs(frame.midX - visible.midX) <= 1, "Fallback panel did not open at the top center")
            }
            print("Hidden-icon recovery checked at", frame, "under", String(describing: bar?.frame))
            delegate.statusButton?.performClick(nil)
            check(visiblePanels().isEmpty, "Icon did not close the reopened panel")
            delegate.statusButton?.performClick(nil)
            guard let next = visiblePanels().first else { fail("Could not reopen the controls") }
            let hide = next.controls.iconSwitch
            hide.state = .off
            hide.sendAction(hide.action, to: hide.target)
            _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: true)
            delegate.activateStatusItem(option: false)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.65) {
            check(visiblePanels().isEmpty, "A cancelled restore brought the controls back")
            print("Display selection, corner resizing, icon recovery and second-click dismissal passed.")
            delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
            check(visibleStrips().isEmpty && visibleCorners().isEmpty, "Windows remain after teardown")
            print("Teardown passed.")
            app.delegate = nil
            app.terminate(nil)
        }
        withExtendedLifetime(delegate) { app.run() }
    }

    @MainActor static func visibleStrips() -> [StripWindow] {
        NSApp.windows.compactMap { $0 as? StripWindow }.filter(\.isVisible)
    }

    @MainActor static func visibleCorners() -> [CornerWindow] {
        NSApp.windows.compactMap { $0 as? CornerWindow }.filter(\.isVisible)
    }

    @MainActor static func visiblePanels() -> [ControlPanel] {
        NSApp.windows.compactMap { $0 as? ControlPanel }.filter(\.isVisible)
    }

    static func check(_ condition: Bool, _ message: String) {
        if !condition { fail(message) }
    }

    static func fail(_ message: String) -> Never {
        print("Smoke test failed. \(message)")
        exit(1)
    }
}
