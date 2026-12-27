import AppKit
import ServiceManagement

/// A compact native panel. None of its views or artwork are loaded until the first click.
@MainActor
final class Controls: NSViewController {
    var sizeChanged: ((NSSize) -> Void)?
    private let login: LoginItem
    private let toggle: () -> Void
    private let changeCorners: (CornerSize) -> Void
    private let changeBottom: (Bool) -> Void
    private let changeDisplays: (DisplayScope) -> Void
    private let hideIcon: () -> Void
    private let reset: () -> Void
    private let quit: () -> Void
    private let settingsView = NSView()
    private let privacyButton = NSButton(title: "Privacy", target: nil, action: nil)
    private var policy: NSView?
    let preview: MenuPreview
    let blackSwitch = NSSwitch()
    let cornerPicker = NSSegmentedControl(
        labels: CornerSize.allCases.map(\.label), trackingMode: .selectOne, target: nil, action: nil)
    let displayPicker = NSSegmentedControl(
        labels: DisplayScope.allCases.map(\.label), trackingMode: .selectOne, target: nil, action: nil)
    let iconSwitch = NSSwitch()
    let bottomSwitch = NSSwitch()
    let loginSwitch = NSSwitch()
    let hint = NSTextField(labelWithString: "")
    let loginNote = NSButton(title: "", target: nil, action: nil)
    private let quitRow = QuitButton()

    init(
        login: LoginItem = LoginItem(), scene: NSImage? = nil, toggle: @escaping () -> Void,
        changeCorners: @escaping (CornerSize) -> Void = { _ in },
        changeBottom: @escaping (Bool) -> Void = { _ in },
        changeDisplays: @escaping (DisplayScope) -> Void = { _ in },
        hideIcon: @escaping () -> Void = {}, reset: @escaping () -> Void = {},
        quit: @escaping () -> Void
    ) {
        self.login = login
        self.toggle = toggle
        self.changeCorners = changeCorners
        self.changeBottom = changeBottom
        self.changeDisplays = changeDisplays
        self.hideIcon = hideIcon
        self.reset = reset
        self.quit = quit
        self.preview = MenuPreview(scene: scene)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        let root = NSView()
        let mainLabel = label("Black menu bar", size: 15, weight: .semibold)
        let cornersLabel = label("Corners", size: 13, weight: .regular)
        let bottomLabel = label("Round bottom corners", size: 13, weight: .regular)
        let displaysLabel = label("Displays", size: 13, weight: .regular)
        let iconLabel = label("Show Inkbar icon", size: 13, weight: .regular)
        let iconHint = label("Reopen Inkbar to bring it back", size: 11.5, weight: .regular)
        iconHint.textColor = .secondaryLabelColor
        let loginLabel = label("Open at Login", size: 13, weight: .regular)
        hint.font = .systemFont(ofSize: 11.5)
        hint.textColor = .secondaryLabelColor
        hint.lineBreakMode = .byTruncatingTail
        hint.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        configure(blackSwitch, label: mainLabel, action: #selector(toggleBar))
        configure(iconSwitch, label: iconLabel, action: #selector(changeIcon))
        iconSwitch.state = .on
        iconSwitch.setAccessibilityHelp("Turn off to hide the icon. Reopen Inkbar to restore it.")
        configure(cornerPicker, label: cornersLabel, action: #selector(setCorners))
        configure(bottomSwitch, label: bottomLabel, action: #selector(setBottom))
        bottomSwitch.toolTip = "Use the same size at the two bottom edges of the display."
        bottomSwitch.setAccessibilityHelp(bottomSwitch.toolTip)
        configure(displayPicker, label: displaysLabel, action: #selector(setDisplays))
        for picker in [cornerPicker, displayPicker] {
            picker.controlSize = .small
            picker.segmentDistribution = .fillProportionally
        }
        cornerPicker.setAccessibilityHelp("Fill both top corners behind windows. Also visible on the desktop.")
        displayPicker.setAccessibilityHelp("Choose which displays have a black menu bar.")
        for size in CornerSize.allCases {
            let help =
                size == .off
                ? "Keep the edge straight" : "Fill the desktop corners with a radius of \(Int(size.radius)) points"
            cornerPicker.setToolTip(help, forSegment: size.rawValue)
        }
        displayPicker.setToolTip("Every display with a menu bar", forSegment: DisplayScope.all.rawValue)
        displayPicker.setToolTip("Only the Mac’s built-in screen", forSegment: DisplayScope.builtIn.rawValue)
        displayPicker.setToolTip("Only external displays", forSegment: DisplayScope.external.rawValue)
        configure(loginSwitch, label: loginLabel, action: #selector(changeLogin))
        preview.target = self
        preview.action = #selector(toggleBar)
        loginNote.isBordered = false
        loginNote.font = .systemFont(ofSize: 11.5)
        loginNote.contentTintColor = .linkColor
        loginNote.alignment = .left
        loginNote.target = self
        loginNote.action = #selector(openLoginSettings)
        loginNote.isHidden = true
        quitRow.target = self
        quitRow.action = #selector(quitApp)
        privacyButton.isBordered = false
        privacyButton.imagePosition = .imageLeading
        privacyButton.image = NSImage(systemSymbolName: "lock.shield", accessibilityDescription: nil)
        privacyButton.contentTintColor = .secondaryLabelColor
        privacyButton.font = .systemFont(ofSize: 12)
        privacyButton.alignment = .left
        privacyButton.target = self
        privacyButton.action = #selector(showPrivacy)
        privacyButton.setAccessibilityHelp("Read Inkbar’s privacy policy offline")

        let main = NSStackView(views: [mainLabel, hint])
        main.orientation = .vertical
        main.alignment = .leading
        main.spacing = 2
        main.setHuggingPriority(.required, for: .vertical)
        let icon = NSStackView(views: [iconLabel, iconHint])
        icon.orientation = .vertical
        icon.alignment = .leading
        icon.spacing = 2
        icon.setHuggingPriority(.required, for: .vertical)
        let secondary = NSStackView(views: [loginLabel, loginNote])
        secondary.orientation = .vertical
        secondary.alignment = .leading
        secondary.spacing = 3
        secondary.setHuggingPriority(.required, for: .vertical)

        let divider = NSBox()
        divider.boxType = .separator
        for child in [
            preview, main, blackSwitch, cornersLabel, cornerPicker, displaysLabel, displayPicker,
            bottomLabel, bottomSwitch, secondary, loginSwitch, icon, iconSwitch,
        ] {
            child.translatesAutoresizingMaskIntoConstraints = false
            settingsView.addSubview(child)
        }
        for child in [settingsView, divider, privacyButton, quitRow] {
            child.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(child)
        }
        NSLayoutConstraint.activate([
            root.widthAnchor.constraint(equalToConstant: 328),
            settingsView.topAnchor.constraint(equalTo: root.topAnchor),
            settingsView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            settingsView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            preview.topAnchor.constraint(equalTo: settingsView.topAnchor, constant: 14),
            preview.centerXAnchor.constraint(equalTo: settingsView.centerXAnchor),
            preview.widthAnchor.constraint(equalToConstant: 300),
            preview.heightAnchor.constraint(equalToConstant: 104),

            main.leadingAnchor.constraint(equalTo: settingsView.leadingAnchor, constant: 20),
            main.topAnchor.constraint(equalTo: preview.bottomAnchor, constant: 15),
            main.trailingAnchor.constraint(lessThanOrEqualTo: blackSwitch.leadingAnchor, constant: -8),
            blackSwitch.centerYAnchor.constraint(equalTo: main.centerYAnchor),
            blackSwitch.trailingAnchor.constraint(equalTo: settingsView.trailingAnchor, constant: -20),

            cornerPicker.topAnchor.constraint(equalTo: main.bottomAnchor, constant: 16),
            cornerPicker.trailingAnchor.constraint(equalTo: blackSwitch.trailingAnchor),
            cornerPicker.widthAnchor.constraint(equalToConstant: 214),
            cornersLabel.leadingAnchor.constraint(equalTo: main.leadingAnchor),
            cornersLabel.centerYAnchor.constraint(equalTo: cornerPicker.centerYAnchor),
            cornersLabel.trailingAnchor.constraint(lessThanOrEqualTo: cornerPicker.leadingAnchor, constant: -5),
            displayPicker.topAnchor.constraint(equalTo: cornerPicker.bottomAnchor, constant: 12),
            displayPicker.trailingAnchor.constraint(equalTo: blackSwitch.trailingAnchor),
            displayPicker.widthAnchor.constraint(equalTo: cornerPicker.widthAnchor),
            displaysLabel.leadingAnchor.constraint(equalTo: main.leadingAnchor),
            displaysLabel.centerYAnchor.constraint(equalTo: displayPicker.centerYAnchor),
            displaysLabel.trailingAnchor.constraint(lessThanOrEqualTo: displayPicker.leadingAnchor, constant: -5),

            bottomLabel.topAnchor.constraint(equalTo: displayPicker.bottomAnchor, constant: 17),
            bottomLabel.leadingAnchor.constraint(equalTo: main.leadingAnchor),
            bottomLabel.trailingAnchor.constraint(lessThanOrEqualTo: bottomSwitch.leadingAnchor, constant: -8),
            bottomSwitch.trailingAnchor.constraint(equalTo: blackSwitch.trailingAnchor),
            bottomSwitch.centerYAnchor.constraint(equalTo: bottomLabel.centerYAnchor),
            secondary.topAnchor.constraint(equalTo: bottomLabel.bottomAnchor, constant: 17),
            secondary.leadingAnchor.constraint(equalTo: main.leadingAnchor),
            secondary.trailingAnchor.constraint(lessThanOrEqualTo: loginSwitch.leadingAnchor, constant: -8),
            loginSwitch.trailingAnchor.constraint(equalTo: blackSwitch.trailingAnchor),
            loginSwitch.centerYAnchor.constraint(equalTo: loginLabel.centerYAnchor),

            icon.topAnchor.constraint(equalTo: secondary.bottomAnchor, constant: 18),
            icon.leadingAnchor.constraint(equalTo: main.leadingAnchor),
            icon.trailingAnchor.constraint(lessThanOrEqualTo: iconSwitch.leadingAnchor, constant: -8),
            iconSwitch.centerYAnchor.constraint(equalTo: icon.centerYAnchor),
            iconSwitch.trailingAnchor.constraint(equalTo: blackSwitch.trailingAnchor),

            settingsView.bottomAnchor.constraint(equalTo: icon.bottomAnchor, constant: 14),
            divider.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            divider.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            divider.topAnchor.constraint(equalTo: settingsView.bottomAnchor),
            privacyButton.leadingAnchor.constraint(equalTo: divider.leadingAnchor),
            privacyButton.centerYAnchor.constraint(equalTo: quitRow.centerYAnchor),
            privacyButton.heightAnchor.constraint(equalTo: quitRow.heightAnchor),
            privacyButton.trailingAnchor.constraint(lessThanOrEqualTo: quitRow.leadingAnchor, constant: -12),
            quitRow.topAnchor.constraint(equalTo: divider.bottomAnchor, constant: 5),
            quitRow.widthAnchor.constraint(equalToConstant: 129),
            quitRow.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -9),
            quitRow.heightAnchor.constraint(equalToConstant: 32),
            quitRow.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -8),
        ])
        view = root
        updateLogin()
    }

    func update(
        enabled: Bool, activeDisplays: Int, reducedTransparency: Bool, cornerSize: CornerSize = .off,
        displayScope: DisplayScope = .all, roundBottom: Bool = false
    ) {
        _ = view
        preview.isBlack = enabled
        preview.cornerSize = enabled ? cornerSize : .off
        preview.roundBottom = roundBottom
        blackSwitch.state = enabled ? .on : .off
        cornerPicker.selectedSegment = cornerSize.rawValue
        cornerPicker.isEnabled = enabled
        bottomSwitch.state = roundBottom ? .on : .off
        bottomSwitch.isEnabled = enabled && cornerSize != .off
        bottomSwitch.toolTip =
            cornerSize == .off ? "Select a corner size first." : "Use the same size at the bottom of the display."
        displayPicker.selectedSegment = displayScope.rawValue
        displayPicker.isEnabled = enabled
        if enabled && activeDisplays == 0 {
            hint.stringValue =
                switch displayScope {
                case .all: "Paused while the menu bar is hidden"
                case .builtIn: "Waiting for a built-in menu bar"
                case .external: "Waiting for an external menu bar"
                }
        } else if enabled && reducedTransparency {
            hint.stringValue = "Reduce Transparency can hide the effect"
        } else {
            hint.stringValue = "Option-click the icon to toggle"
        }
        blackSwitch.setAccessibilityHelp(hint.stringValue)
        resize()
    }

    func updateLogin(failed: Bool = false, requested: Bool? = nil) {
        let state = login.state
        let registered = state == .on || state == .needsApproval
        loginSwitch.state = registered ? .on : .off
        let note: String
        if state == .needsApproval {
            note = "Allow Inkbar in Login Items…"
        } else if failed || requested.map({ $0 != registered }) == true {
            note = registered ? "Remove Inkbar in Login Items…" : "Add Inkbar in Login Items…"
        } else {
            note = ""
        }
        loginNote.title = note
        loginNote.isHidden = note.isEmpty
        loginSwitch.setAccessibilityHelp(note.isEmpty ? "Start Inkbar when you sign in" : note)
        resize()
    }

    private func resize() {
        view.layoutSubtreeIfNeeded()
        let size = view.fittingSize
        if preferredContentSize != size {
            preferredContentSize = size
            sizeChanged?(size)
        }
        if view.window == nil { view.setFrameSize(size) }
    }

    private func label(_ title: String, size: CGFloat, weight: NSFont.Weight) -> NSTextField {
        let field = NSTextField(labelWithString: title)
        field.font = .systemFont(ofSize: size, weight: weight)
        return field
    }

    private func configure(_ control: NSControl, label: NSTextField, action: Selector) {
        control.target = self
        control.action = action
        control.setAccessibilityLabel(label.stringValue)
        control.setAccessibilityTitleUIElement(label)
        control.setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    @objc private func toggleBar() { toggle() }
    @objc private func setCorners() {
        if let size = CornerSize(rawValue: cornerPicker.selectedSegment) { changeCorners(size) }
    }
    @objc private func setBottom() { changeBottom(bottomSwitch.state == .on) }
    @objc private func setDisplays() {
        if let scope = DisplayScope(rawValue: displayPicker.selectedSegment) { changeDisplays(scope) }
    }
    @objc private func changeIcon() {
        if iconSwitch.state == .off { hideIcon() }
    }
    @objc private func resetAppearance() {
        reset()
        showPrivacy()
    }

    @objc private func showPrivacy() {
        if let policy {
            policy.removeFromSuperview()
            self.policy = nil
            settingsView.isHidden = false
            privacyButton.title = "Privacy"
            privacyButton.image = NSImage(systemSymbolName: "lock.shield", accessibilityDescription: nil)
            privacyButton.setAccessibilityHelp("Read Inkbar’s privacy policy offline")
            return
        }

        let heading = label("Privacy", size: 17, weight: .semibold)
        let text = NSTextField(
            wrappingLabelWithString: """
                Inkbar works offline. It collects and shares no personal data. There are no ads or analytics.

                It uses display dimensions to draw the bar. It never captures your screen, reads your wallpaper or inspects other apps.

                Bar, corner, display and icon preferences stay on this Mac. Reset clears them. macOS manages Open at Login separately.
                """)
        text.font = .systemFont(ofSize: 12.5)
        text.preferredMaxLayoutWidth = 286
        let resetButton = NSButton(title: "Reset appearance", target: self, action: #selector(resetAppearance))
        resetButton.bezelStyle = .rounded
        resetButton.toolTip = "Restore a straight black bar on all displays. Keep Open at Login as it is."
        resetButton.setAccessibilityHelp(resetButton.toolTip)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let license = NSTextField(
            wrappingLabelWithString: """
                Inkbar\(version.map { " " + $0 } ?? "")
                Free to use and share with matching source. No resale or monetization.
                """)
        license.textColor = .secondaryLabelColor
        license.font = .systemFont(ofSize: 11.5)
        license.preferredMaxLayoutWidth = 286
        let policy = NSStackView(views: [heading, text, resetButton, license])
        policy.setCustomSpacing(20, after: resetButton)
        policy.orientation = .vertical
        policy.alignment = .leading
        policy.spacing = 12
        policy.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(policy)
        NSLayoutConstraint.activate([
            policy.leadingAnchor.constraint(equalTo: settingsView.leadingAnchor, constant: 21),
            policy.trailingAnchor.constraint(equalTo: settingsView.trailingAnchor, constant: -21),
            policy.topAnchor.constraint(equalTo: settingsView.topAnchor, constant: 18),
            text.widthAnchor.constraint(equalTo: policy.widthAnchor),
            license.widthAnchor.constraint(equalTo: policy.widthAnchor),
        ])
        self.policy = policy
        settingsView.isHidden = true
        privacyButton.title = "Back"
        privacyButton.image = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: nil)
        privacyButton.setAccessibilityHelp("Back to Inkbar controls")
    }
    @objc private func quitApp() { quit() }
    @objc private func openLoginSettings() { SMAppService.openSystemSettingsLoginItems() }
    @objc private func changeLogin() {
        let requested = loginSwitch.state == .on
        do {
            try login.setEnabled(requested)
            updateLogin(requested: requested)
        } catch {
            updateLogin(failed: true)
        }
    }
}

@MainActor
private final class QuitButton: NSButton {
    private var hovered = false { didSet { needsDisplay = true } }
    private var hoverArea: NSTrackingArea?

    init() {
        super.init(frame: .zero)
        isBordered = false
        title = "Quit Inkbar"
        keyEquivalent = "q"
        keyEquivalentModifierMask = .command
        setAccessibilityLabel(title)
        toolTip = "Quit Inkbar and restore your normal menu bar"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self, userInfo: nil)
        hoverArea = area
        addTrackingArea(area)
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        hovered = false
        super.viewWillMove(toWindow: newWindow)
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }

    override func draw(_ dirtyRect: NSRect) {
        if hovered || isHighlighted {
            NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.14 : 0.075).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9).fill()
        }
        let font = NSFont.systemFont(ofSize: 13)
        for (text, color, right) in [(title, NSColor.labelColor, false), ("⌘Q", .secondaryLabelColor, true)] {
            let style: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
            let size = (text as NSString).size(withAttributes: style)
            let x = right ? bounds.maxX - size.width - 11 : 11
            (text as NSString).draw(at: NSPoint(x: x, y: (bounds.height - size.height) / 2), withAttributes: style)
        }
    }
}
