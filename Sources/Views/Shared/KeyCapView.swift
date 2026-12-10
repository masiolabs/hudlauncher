import Cocoa

// MARK: - Key cap
/// The product's one custom-drawn element: a key as a rounded, bordered cap. The same object in the HUD, Welcome,
/// Help and Settings; only its colours differ (the HUD theme's, or the system's in our windows).
final class KeyCapView: NSView {
    struct Style {
        var font: NSFont
        var height: CGFloat
        var minWidth: CGFloat
        var padding: CGFloat
        var radius: CGFloat
        var text: NSColor
        var fill: NSColor
        var border: NSColor
        /// The bottom edge, one step darker: the cap's only depth. Nil = the border colour.
        var bottomEdge: NSColor?

        /// A cap in the HUD, tinted from the theme's key colour.
        static func hud(_ theme: Theme) -> Style {
            let key = NSColor(hex: theme.keyCap)
            let light = ThemeColor.isLight(theme.background)
            return Style(
                font: .systemFont(ofSize: 12, weight: .semibold), height: 20, minWidth: 24, padding: 6, radius: 5,
                text: key, fill: key.withAlphaComponent(light ? 0.10 : 0.11),
                border: key.withAlphaComponent(light ? 0.45 : 0.34), bottomEdge: nil)
        }

        /// White in light, 9% white in dark (brand book: the cap's fill in system windows).
        static let systemFill = dynamic(light: .white, dark: NSColor.white.withAlphaComponent(0.09))

        static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
            NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            }
        }

        /// A cap in our system windows (Settings, Welcome), following light and dark.
        static func system(height: CGFloat = 20) -> Style {
            let hero = height >= 24
            return Style(
                font: .systemFont(ofSize: hero ? 14 : 11.5, weight: .semibold), height: height, minWidth: height,
                padding: 5, radius: hero ? 6 : 5, text: .labelColor, fill: systemFill,
                border: dynamic(
                    light: NSColor.black.withAlphaComponent(0.22), dark: NSColor.white.withAlphaComponent(0.26)),
                bottomEdge: dynamic(
                    light: NSColor.black.withAlphaComponent(0.38), dark: NSColor.white.withAlphaComponent(0.14)))
        }
    }

    var text: String { didSet { invalidateIntrinsicContentSize(); needsDisplay = true } }
    var style: Style { didSet { invalidateIntrinsicContentSize(); needsDisplay = true } }
    /// A wider cap than its text needs (all caps of a HUD column share the widest one's width).
    var minimumWidth: CGFloat = 0 { didSet { invalidateIntrinsicContentSize() } }

    init(text: String, style: Style) {
        self.text = text
        self.style = style
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// The width a cap with this text needs in this style.
    static func width(of text: String, style: Style) -> CGFloat {
        let w = (text as NSString).size(withAttributes: [.font: style.font]).width
        return max(style.minWidth, ceil(w) + style.padding * 2)
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: max(minimumWidth, KeyCapView.width(of: text, style: style)), height: style.height)
    }

    override func accessibilityValue() -> Any? { text }
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        // Dynamic system colours resolve against the view's appearance while drawing.
        let rect = NSRect(
            x: 0.5, y: (bounds.height - style.height) / 2 + 0.5, width: bounds.width - 1, height: style.height - 1)
        let path = NSBezierPath(roundedRect: rect, xRadius: style.radius, yRadius: style.radius)
        style.fill.setFill(); path.fill()
        style.border.setStroke(); path.lineWidth = 1; path.stroke()
        if let edge = style.bottomEdge {
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: NSRect(x: 0, y: rect.maxY - 2, width: bounds.width, height: 3)).addClip()
            edge.setStroke(); path.stroke()
            NSGraphicsContext.restoreGraphicsState()
        }
        let attributes: [NSAttributedString.Key: Any] = [.font: style.font, .foregroundColor: style.text]
        let size = (text as NSString).size(withAttributes: attributes)
        (text as NSString).draw(
            at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2), withAttributes: attributes)
    }
}
