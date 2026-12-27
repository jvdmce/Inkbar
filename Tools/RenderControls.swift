// Renders only our own offscreen AppKit views. The sample login service makes no system changes.
import AppKit
import ServiceManagement

@MainActor
private final class ExampleLogin: LoginService {
    var status = SMAppService.Status.notRegistered
    func register() throws { status = .enabled }
    func unregister() throws { status = .notRegistered }
}

@main
enum RenderControls {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let scene = NSImage(contentsOf: root.appendingPathComponent("Resources/Dusk@2x.png"))!
        let output = root.appendingPathComponent(".build/controls")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for dark in [true, false] {
            for mode in [
                "on", "off", "small", "corners", "large", "external", "privacy", "approval", "failure", "accessibility",
                "hidden",
            ] {
                let stub = ExampleLogin()
                if mode == "approval" { stub.status = .requiresApproval }
                let controls = Controls(login: LoginItem(service: stub), scene: scene, toggle: {}, quit: {})
                let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
                let name = (dark ? "dark-" : "light-") + mode
                let window = NSWindow(
                    contentRect: NSRect(x: 0, y: 0, width: 328, height: 270),
                    styleMask: .borderless, backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.appearance = appearance
                window.backgroundColor = .windowBackgroundColor
                controls.update(
                    enabled: mode != "off", activeDisplays: mode == "hidden" ? 0 : 1,
                    reducedTransparency: mode == "accessibility",
                    cornerSize: ["small": CornerSize.small, "corners": .medium, "large": .large, "external": .medium][
                        mode] ?? .off,
                    displayScope: mode == "external" ? .external : .all,
                    roundBottom: mode == "large" || mode == "external")
                if mode == "failure" { controls.updateLogin(failed: true) }
                let view = controls.view
                window.contentViewController = controls
                window.setContentSize(controls.preferredContentSize)
                if mode == "privacy" {
                    let button = view.subviews.compactMap { $0 as? NSButton }.first { $0.title == "Privacy" }!
                    button.performClick(nil)
                }
                view.layoutSubtreeIfNeeded()
                print(name, view.bounds.size, controls.blackSwitch.frame, controls.loginSwitch.frame)
                for part in view.subviews where part.hasAmbiguousLayout {
                    print("Ambiguous", part.className)
                }
                let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                appearance.performAsCurrentDrawingAppearance {
                    view.cacheDisplay(in: view.bounds, to: rep)
                    NSGraphicsContext.saveGraphicsState()
                    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                    NSColor.windowBackgroundColor.setFill()
                    NSRect(origin: .zero, size: NSSize(width: rep.pixelsWide, height: rep.pixelsHigh))
                        .fill(using: .destinationOver)
                    NSGraphicsContext.restoreGraphicsState()
                }
                // The window's native color space can embed a device-specific display profile.
                let portable = rep.converting(to: .sRGB, renderingIntent: .relativeColorimetric)!
                let data = portable.representation(using: .png, properties: [:])!
                try data.write(to: output.appendingPathComponent(name + ".png"))
                window.close()
            }
        }
    }
}
