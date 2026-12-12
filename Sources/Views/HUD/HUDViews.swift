import Cocoa

// MARK: - HUD window and rows
/// The borderless HUD panel. It can become key, so keys reach it when the event tap cannot see them.
final class HUDWindow: NSWindow {
    var onKeyDown: ((NSEvent) -> Void)?
    override var canBecomeKey: Bool { return true }
    override var canBecomeMain: Bool { return true }
    override func keyDown(with event: NSEvent) { onKeyDown?(event) }
}

/// The colours of the HUD, all derived from the theme's four: surfaces are tints of the theme's own text and key
/// colours, never black or white overlays, so a light theme reads as well as a dark one.
struct HUDPalette {
    let background: NSColor
    let text: NSColor
    let label: NSColor
    let key: NSColor
    let hover: NSColor
    let border: NSColor
    let line: NSColor

    init(_ theme: Theme) {
        let light = ThemeColor.isLight(theme.background)
        background = NSColor(hex: theme.background)
        text = NSColor(hex: theme.text)
        label = NSColor(hex: theme.accent)
        key = NSColor(hex: theme.keyCap)
        hover = text.withAlphaComponent(light ? 0.07 : 0.08)
        border = text.withAlphaComponent(light ? 0.12 : 0.10)
        line = text.withAlphaComponent(light ? 0.10 : 0.08)
    }
}

/// The geometry of one HUD row: cap, then the icon or window picture, then the name.
enum HUDRowMetrics {
    static let inset: CGFloat = 6
    static let gap: CGFloat = 8
    static let iconSize: CGFloat = 16
    static let trailing: CGFloat = 10
    static let nameFont = NSFont.systemFont(ofSize: 13, weight: .medium)
    static let minColumnWidth: CGFloat = 120
    static let maxColumnWidth: CGFloat = 260

    /// The width of a column whose widest cap is `capWidth` and longest name is `nameWidth`; `icons` = the column
    /// has icons or window pictures (a column without any puts the name right after the cap).
    static func columnWidth(capWidth: CGFloat, nameWidth: CGFloat, icons: Bool = true) -> CGFloat {
        let w = inset + capWidth + gap + (icons ? iconSize + gap : 0) + ceil(nameWidth) + trailing
        return min(maxColumnWidth, max(minColumnWidth, w))
    }
}

/// One HUD command: key cap first, then the app icon or a picture of the window command, then the name;
/// highlighted under the mouse; runs `action` on click.
final class HUDRowView: NSView {
    var action: (() -> Void)?
    let cap: KeyCapView
    private let iconView: NSView?
    private let nameLabel: NSTextField
    private let palette: HUDPalette
    private var hovered = false { didSet { needsDisplay = true } }

    /// Leaves room for an icon before the name (the column has icons), even when this row has none.
    let reservesIcon: Bool

    init(
        key: String, name: String, icon: NSView?, reservesIcon: Bool, capWidth: CGFloat, palette: HUDPalette,
        theme: Theme
    ) {
        self.reservesIcon = reservesIcon || icon != nil
        self.palette = palette
        cap = KeyCapView(text: KeyCap.text(key), style: .hud(theme))
        cap.minimumWidth = capWidth
        iconView = icon
        nameLabel = NSTextField(labelWithString: name)
        nameLabel.font = HUDRowMetrics.nameFont
        nameLabel.textColor = palette.text
        nameLabel.lineBreakMode = .byTruncatingTail
        super.init(frame: .zero)
        addSubview(cap)
        if let icon = icon { addSubview(icon) }
        addSubview(nameLabel)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("\(KeyCap.text(key)) \(name)")
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self,
                userInfo: nil))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() {
        super.layout()
        typealias M = HUDRowMetrics
        let capSize = cap.intrinsicContentSize
        cap.frame = NSRect(
            x: M.inset, y: ((bounds.height - capSize.height) / 2).rounded(), width: capSize.width,
            height: capSize.height)
        let iconX = cap.frame.maxX + M.gap
        if let icon = iconView {
            let size = icon is WindowGlyphView ? icon.fittingSize : NSSize(width: M.iconSize, height: M.iconSize)
            icon.frame = NSRect(
                x: iconX + (M.iconSize - size.width) / 2, y: ((bounds.height - size.height) / 2).rounded(),
                width: size.width, height: size.height)
        }
        let nameX = reservesIcon ? iconX + M.iconSize + M.gap : iconX
        let nameHeight = nameLabel.intrinsicContentSize.height
        nameLabel.frame = NSRect(
            x: nameX, y: ((bounds.height - nameHeight) / 2).rounded(), width: max(0, bounds.width - nameX - 4),
            height: nameHeight)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard hovered else { return }
        palette.hover.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
    }

    override func mouseEntered(with event: NSEvent) { hovered = true; NSCursor.pointingHand.set() }
    override func mouseExited(with event: NSEvent) { hovered = false; NSCursor.arrow.set() }
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { action?() }
    }
    override func accessibilityPerformPress() -> Bool { action?(); return true }
}

// MARK: - Window command picture
/// A small picture of what a window command does: a screen outline with the part the window takes filled in, an
/// arrow for focus moves, two screens for display moves. Drawn in the HUD's label colour, never in key green.
final class WindowGlyphView: NSView {
    let command: WindowCommand
    var color: NSColor { didSet { needsDisplay = true } }

    init(command: WindowCommand, color: NSColor) {
        self.command = command
        self.color = color
        super.init(frame: NSRect(x: 0, y: 0, width: 16, height: 12))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var fittingSize: NSSize { NSSize(width: 16, height: 12) }
    override var isFlipped: Bool { true }

    /// Draws at any size: the 16 x 12 picture scaled to fit the bounds, centred.
    override func draw(_ dirtyRect: NSRect) {
        WindowGlyphView.draw(command, color: color, in: bounds)
    }

    /// The picture as a template image of `size` (for buttons and menus, which tint it).
    static func image(_ command: WindowCommand, size: NSSize = NSSize(width: 20, height: 15)) -> NSImage {
        let image = NSImage(size: size, flipped: true) { rect in
            WindowGlyphView.draw(command, color: .black, in: rect)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = command.title
        return image
    }

    /// Draws the picture of `command` into `rect` of a flipped context.
    static func draw(_ command: WindowCommand, color: NSColor, in rect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let scale = min(rect.width / 16, rect.height / 12)
        context.saveGState()
        context.translateBy(x: rect.midX - 8 * scale, y: rect.midY - 6 * scale)
        context.scaleBy(x: scale, y: scale)
        drawUnit(command, color: color)
        context.restoreGState()
    }

    /// The 16 x 12 picture, top-left origin.
    private static func drawUnit(_ command: WindowCommand, color: NSColor) {
        func fill(_ rect: NSRect, radius: CGFloat = 1) {
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
        }
        let screen = NSRect(x: 0.5, y: 0.5, width: 15, height: 11)
        color.setStroke()
        let outline = NSBezierPath(roundedRect: screen, xRadius: 2, yRadius: 2)
        outline.lineWidth = 1
        color.withAlphaComponent(0.9).setFill()
        let inner = screen.insetBy(dx: 2, dy: 2)
        switch command {
        case .left:
            outline.stroke(); fill(NSRect(x: inner.minX, y: inner.minY, width: inner.width / 2, height: inner.height))
        case .right:
            outline.stroke()
            fill(NSRect(x: inner.midX, y: inner.minY, width: inner.width / 2, height: inner.height))
        case .top:
            outline.stroke(); fill(NSRect(x: inner.minX, y: inner.minY, width: inner.width, height: inner.height / 2))
        case .bottom:
            outline.stroke()
            fill(NSRect(x: inner.minX, y: inner.midY, width: inner.width, height: inner.height / 2))
        case .maximize: outline.stroke(); fill(inner)
        case .fullscreen: fill(screen.insetBy(dx: 0, dy: 0))
        case .focusLeft, .focusRight, .focusUp, .focusDown:
            outline.stroke()
            arrow(command.focusDirection ?? .left, in: inner)
        case .displayLeft, .displayRight, .displayUp, .displayDown:
            guard let (from, to) = Self.displayScreens(command) else { return }
            let a = NSBezierPath(roundedRect: from, xRadius: 1.5, yRadius: 1.5); a.lineWidth = 1; a.stroke()
            fill(to.insetBy(dx: 0, dy: 0), radius: 1.5)
        }
    }

    /// The two screens of a display move, in the view's top-left coordinates: the window's screen (outlined) and
    /// the one it goes to (filled), side by side for left/right, one above the other for up/down.
    static func displayScreens(_ command: WindowCommand) -> (from: NSRect, to: NSRect)? {
        switch command {
        case .displayRight:
            return (NSRect(x: 0.5, y: 2.5, width: 7, height: 7), NSRect(x: 8.5, y: 0.5, width: 7, height: 11))
        case .displayLeft:
            return (NSRect(x: 8.5, y: 2.5, width: 7, height: 7), NSRect(x: 0.5, y: 0.5, width: 7, height: 11))
        case .displayUp:
            return (NSRect(x: 3.5, y: 7, width: 9, height: 4.5), NSRect(x: 2, y: 0.5, width: 12, height: 5.5))
        case .displayDown:
            return (NSRect(x: 3.5, y: 0.5, width: 9, height: 4.5), NSRect(x: 2, y: 6, width: 12, height: 5.5))
        default:
            return nil
        }
    }

    private static func arrow(_ direction: FocusDirection, in r: NSRect) {
        let p = NSBezierPath()
        let c = NSPoint(x: r.midX, y: r.midY)
        let s: CGFloat = 3
        switch direction {
        case .left:
            p.move(to: NSPoint(x: c.x - s, y: c.y)); p.line(to: NSPoint(x: c.x + s, y: c.y - s));
            p.line(to: NSPoint(x: c.x + s, y: c.y + s))
        case .right:
            p.move(to: NSPoint(x: c.x + s, y: c.y)); p.line(to: NSPoint(x: c.x - s, y: c.y - s));
            p.line(to: NSPoint(x: c.x - s, y: c.y + s))
        case .up:
            p.move(to: NSPoint(x: c.x, y: c.y - s)); p.line(to: NSPoint(x: c.x - s, y: c.y + s));
            p.line(to: NSPoint(x: c.x + s, y: c.y + s))
        case .down:
            p.move(to: NSPoint(x: c.x, y: c.y + s)); p.line(to: NSPoint(x: c.x - s, y: c.y - s));
            p.line(to: NSPoint(x: c.x + s, y: c.y - s))
        }
        p.close()
        p.fill()
    }
}

/// The HUD footer's "esc close": an esc cap and the word "close", a button that closes the HUD like esc.
/// Highlighted under the mouse and clickable only while it has an `action` (the Appearance preview has none).
final class HUDCloseButton: NSView {
    static let font = NSFont.systemFont(ofSize: 11, weight: .medium)
    /// Room around the cap and the word, so the highlight does not touch them.
    static let padding: CGFloat = 5
    private static let gap: CGFloat = 5

    var action: (() -> Void)? {
        didSet { setAccessibilityEnabled(action != nil) }
    }
    private let cap: KeyCapView
    private let word: NSTextField
    private let palette: HUDPalette
    private var hovered = false { didSet { needsDisplay = true } }

    init(palette: HUDPalette) {
        self.palette = palette
        var style = KeyCapView.Style.hud(Theme.defaultTheme)
        style.font = .systemFont(ofSize: 10, weight: .semibold)
        style.height = 16; style.minWidth = 20; style.padding = 4; style.radius = 4
        style.text = palette.label
        style.fill = palette.label.withAlphaComponent(0.10)
        style.border = palette.label.withAlphaComponent(0.35)
        cap = KeyCapView(text: "esc", style: style)
        word = NSTextField(labelWithString: "close")
        word.font = HUDCloseButton.font; word.textColor = palette.label
        word.sizeToFit()
        let capSize = cap.intrinsicContentSize
        let p = HUDCloseButton.padding
        let height = max(capSize.height, word.frame.height) + 2 * p
        super.init(
            frame: NSRect(
                x: 0, y: 0, width: p + capSize.width + HUDCloseButton.gap + word.frame.width + p, height: height))
        cap.frame = NSRect(
            x: p, y: ((height - capSize.height) / 2).rounded(), width: capSize.width, height: capSize.height)
        word.frame.origin = NSPoint(
            x: cap.frame.maxX + HUDCloseButton.gap, y: ((height - word.frame.height) / 2).rounded())
        addSubview(cap)
        addSubview(word)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Close the HUD")
        setAccessibilityEnabled(false)
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self,
                userInfo: nil))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func draw(_ dirtyRect: NSRect) {
        guard hovered else { return }
        palette.hover.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
    }

    override func mouseEntered(with event: NSEvent) {
        guard action != nil else { return }
        hovered = true; NSCursor.pointingHand.set()
    }
    override func mouseExited(with event: NSEvent) {
        guard hovered else { return }
        hovered = false; NSCursor.arrow.set()
    }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { action?() }
    }
    override func accessibilityPerformPress() -> Bool {
        guard let action else { return false }
        action()
        return true
    }
}
