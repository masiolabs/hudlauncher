import Cocoa

// MARK: - Settings UI helpers
/// A view laid out top-down (y grows downwards), which keeps the Settings layout code readable.
class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// A group box whose layer colours are re-resolved when the window's look changes (CGColors are static).
final class TintedBox: FlippedView {
    var tint: NSColor = .labelColor { didSet { updateLayer() } }
    override var wantsUpdateLayer: Bool { true }
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 1
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let strong = tint != .labelColor
            layer?.backgroundColor = tint.withAlphaComponent(strong ? 0.10 : 0.04).cgColor
            layer?.borderColor = (strong ? tint.withAlphaComponent(0.35) : NSColor.separatorColor).cgColor
        }
    }
}

enum SettingsUI {
    static let contentInset: CGFloat = 24

    static func label(
        _ text: String, size: CGFloat = 13, weight: NSFont.Weight = .regular,
        color: NSColor = .labelColor
    ) -> NSTextField {
        let l = NSTextField(labelWithString: text)
        l.font = .systemFont(ofSize: size, weight: weight)
        l.textColor = color
        l.lineBreakMode = .byTruncatingTail
        return l
    }

    static func wrapping(_ text: String, size: CGFloat = 11, color: NSColor = .secondaryLabelColor) -> NSTextField {
        let l = NSTextField(wrappingLabelWithString: text)
        l.font = .systemFont(ofSize: size)
        l.textColor = color
        return l
    }

    /// A small upper-case caption above a field ("NAME IN THE HUD").
    static func caption(_ text: String) -> NSTextField {
        label(text.uppercased(), size: 10, weight: .semibold, color: .secondaryLabelColor)
    }

    static func button(_ title: String, target: AnyObject?, action: Selector?) -> NSButton {
        let b = NSButton(title: title, target: target, action: action)
        b.bezelStyle = .rounded
        b.controlSize = .regular
        return b
    }

    /// A standard bordered button with a red title: an action that destroys something (Delete, Remove).
    static func destructiveButton(_ title: String, target: AnyObject?, action: Selector?) -> NSButton {
        let b = button(title, target: target, action: action)
        b.attributedTitle = NSAttributedString(
            string: title, attributes: [.foregroundColor: NSColor.systemRed, .font: NSFont.systemFont(ofSize: 13)])
        b.sizeToFit()
        return b
    }

    /// A rounded, lightly tinted group (notes, the last-run result, the problems banner): a 4% fill and a hairline,
    /// no dark border. Colours follow light and dark as the window's look changes.
    static func box(color: NSColor = .labelColor) -> NSView {
        let v = TintedBox()
        v.tint = color
        return v
    }

    /// The text height a wrapping label needs at `width`.
    static func height(of field: NSTextField, width: CGFloat) -> CGFloat {
        field.preferredMaxLayoutWidth = width
        let size = field.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: 10_000)) ?? .zero
        return ceil(size.height)
    }

    static func appIcon(path: String?) -> NSImage? {
        guard let path = path, FileManager.default.fileExists(atPath: path) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: path)
        icon.size = NSSize(width: 64, height: 64)
        return icon
    }

    /// A symbol for an action type, used where an entry has no app icon.
    static func typeIcon(_ type: String) -> NSImage? {
        let name: String
        switch ActionType(rawValue: type) {
        case .keys?: name = "keyboard"
        case .shell?: name = "terminal"
        case .window?: name = "macwindow"
        case .app?, nil: name = "app.dashed"
        }
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }
}
