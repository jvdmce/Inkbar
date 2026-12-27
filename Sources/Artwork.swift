import AppKit

/// Coordinates inside the view start at the upper left. The two lower
/// corners use the physical bottom edge, independent of the Dock position.
enum ScreenCorner: CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight
    static let upper: [Self] = [.topLeft, .topRight]

    var isLeft: Bool { self == .topLeft || self == .bottomLeft }
    var isBottom: Bool { self == .bottomLeft || self == .bottomRight }

    func frame(under bar: CGRect, radius: CGFloat, screenBottom: CGFloat) -> CGRect {
        let x = isLeft ? bar.minX : bar.maxX - radius
        let y = isBottom ? screenBottom : bar.minY - radius
        return CGRect(x: x, y: y, width: radius, height: radius)
    }

    @MainActor func fill(in rect: CGRect) {
        let path = NSBezierPath()
        let outer = isLeft ? rect.minX : rect.maxX
        let inner = isLeft ? rect.maxX : rect.minX
        let edge = isBottom ? rect.maxY : rect.minY
        let end = isBottom ? rect.minY : rect.maxY
        // Cubic approximation to the outer portion of a quarter-circle.
        let handle: CGFloat = 0.5522847498307936
        path.move(to: NSPoint(x: outer, y: edge))
        path.line(to: NSPoint(x: inner, y: edge))
        path.curve(
            to: NSPoint(x: outer, y: end),
            controlPoint1: NSPoint(x: inner + (outer - inner) * handle, y: edge),
            controlPoint2: NSPoint(x: outer, y: end + (edge - end) * handle))
        path.close()
        NSColor.black.setFill()
        path.fill()
    }
}

enum InkMark {
    /// The bar stays the same size when the drop changes from filled to outlined.
    static func image(enabled: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.set()
            NSBezierPath(roundedRect: NSRect(x: 1, y: 1, width: 16, height: 2), xRadius: 1, yRadius: 1).fill()
            let drop = NSBezierPath()
            drop.move(to: NSPoint(x: 9, y: 5))
            drop.curve(
                to: NSPoint(x: 14, y: 12), controlPoint1: NSPoint(x: 10, y: 6.4),
                controlPoint2: NSPoint(x: 14, y: 9.5))
            drop.curve(
                to: NSPoint(x: 9, y: 17), controlPoint1: NSPoint(x: 14, y: 15),
                controlPoint2: NSPoint(x: 11.8, y: 17))
            drop.curve(
                to: NSPoint(x: 4, y: 12), controlPoint1: NSPoint(x: 6.2, y: 17),
                controlPoint2: NSPoint(x: 4, y: 15))
            drop.curve(
                to: NSPoint(x: 9, y: 5), controlPoint1: NSPoint(x: 4, y: 9.5),
                controlPoint2: NSPoint(x: 8, y: 6.4))
            drop.close()
            if enabled {
                drop.fill()
            } else {
                drop.transform(using: AffineTransform(translationByX: -9, byY: -11))
                drop.transform(using: AffineTransform(scale: 0.88))
                drop.transform(using: AffineTransform(translationByX: 9, byY: 11))
                drop.lineWidth = 1.65
                drop.lineJoinStyle = .round
                drop.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}

@MainActor
final class MenuPreview: NSButton {
    private let scene: NSImage?
    var isBlack = true {
        didSet { if oldValue != isBlack { needsDisplay = true } }
    }
    var roundBottom = false {
        didSet { if oldValue != roundBottom { needsDisplay = true } }
    }
    var cornerSize = CornerSize.off {
        didSet { if oldValue != cornerSize { needsDisplay = true } }
    }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: 300, height: 104) }

    init(scene: NSImage? = nil) {
        self.scene =
            scene
            ?? Bundle.main.url(forResource: "Dusk@2x", withExtension: "png")
            .flatMap { NSImage(contentsOf: $0) }
        super.init(frame: .zero)
        isBordered = false
        title = ""
        focusRingType = .none
        setAccessibilityElement(false)  // The actual switch has the same action and an accessible name.
        toolTip = "Toggle the black menu bar"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { false }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let mask = NSBezierPath(roundedRect: bounds, xRadius: 13, yRadius: 13)
        mask.addClip()
        NSColor.systemIndigo.setFill()
        bounds.fill()
        scene?.draw(in: bounds, from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
        if isBlack {
            NSColor.black.setFill()
            NSRect(x: 0, y: 0, width: bounds.width, height: 23).fill()
            if cornerSize != .off {
                for side in roundBottom ? ScreenCorner.allCases : ScreenCorner.upper {
                    let size = side.isBottom ? 13 + cornerSize.radius * 0.7 : cornerSize.radius * 0.875
                    let x = side.isLeft ? bounds.minX : bounds.maxX - size
                    let y = side.isBottom ? bounds.maxY - size : 23
                    side.fill(in: CGRect(x: x, y: y, width: size, height: size))
                }
            }
        }
        let title: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: NSColor.white,
        ]
        let clock: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium), .foregroundColor: NSColor.white,
        ]
        drawSymbol("drop.fill", at: 11, width: 11, height: 12)
        ("Inkbar" as NSString).draw(at: NSPoint(x: 27, y: 4.5), withAttributes: title)
        drawSymbol("wifi", at: bounds.width - 83, width: 13, height: 11)
        drawSymbol("battery.100percent", at: bounds.width - 64, width: 18, height: 10)
        ("9:41" as NSString).draw(at: NSPoint(x: bounds.width - 38, y: 5.5), withAttributes: clock)

        if isHighlighted {
            NSColor.white.withAlphaComponent(0.10).setFill()
            bounds.fill()
        }
        NSColor.white.withAlphaComponent(0.2).setStroke()
        mask.lineWidth = 1
        mask.stroke()
    }

    private func drawSymbol(_ name: String, at x: CGFloat, width: CGFloat, height: CGFloat) {
        let config = NSImage.SymbolConfiguration(paletteColors: [.white])
        guard
            let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(config)
        else { return }
        let ratio = min(width / symbol.size.width, height / symbol.size.height)
        let size = NSSize(width: symbol.size.width * ratio, height: symbol.size.height * ratio)
        let rect = NSRect(
            x: x + (width - size.width) / 2, y: 11.5 - size.height / 2,
            width: size.width, height: size.height)
        symbol.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}
