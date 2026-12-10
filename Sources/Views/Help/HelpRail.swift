import Cocoa

// MARK: - Help contents rail
/// The rail beside the Help text: "ON THIS PAGE", then one entry per second-level heading. The entry being read is
/// in the label colour, semibold, with an accent bar on the rail's track; clicking an entry calls `onSelect`.
final class HelpRail: FlippedView {
    static let width: CGFloat = 150
    /// How far below the visible top a heading may be and still count as the one being read.
    static let readingSlack: CGFloat = 20

    var onSelect: ((Int) -> Void)?
    private(set) var current: Int?
    private var entries: [RailEntry] = []

    init(frame: NSRect, titles: [String]) {
        super.init(frame: frame)
        let inset: CGFloat = 12
        let caption = NSTextField(
            labelWithAttributedString: NSAttributedString(
                string: "ON THIS PAGE",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
                    .foregroundColor: NSColor.secondaryLabelColor,
                    .kern: 0.5,
                ]))
        caption.frame = NSRect(x: inset, y: 18, width: frame.width - inset, height: 15)
        addSubview(caption)
        var y: CGFloat = 40
        for (index, title) in titles.enumerated() {
            let entry = RailEntry(title: title, width: frame.width, inset: inset)
            entry.frame.origin = NSPoint(x: 0, y: y)
            entry.onPress = { [weak self] in self?.onSelect?(index) }
            addSubview(entry)
            entries.append(entry)
            y += entry.frame.height
        }
        setAccessibilityRole(.list)
        setAccessibilityLabel("On this page")
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Marks the entry being read (nil: none).
    func setCurrent(_ index: Int?) {
        guard index != current else { return }
        current = index
        for (i, entry) in entries.enumerated() { entry.isCurrent = i == index }
        needsDisplay = true
    }

    /// The entry being read: the last heading whose top is above the visible top plus the slack; the first one
    /// while the text above the first heading is read. `tops` are in document order.
    static func entryBeingRead(tops: [CGFloat], visibleTop: CGFloat) -> Int? {
        guard !tops.isEmpty else { return nil }
        return tops.lastIndex { $0 <= visibleTop + readingSlack } ?? 0
    }

    /// The track: a 2 pt line in the separator colour beside the entries, the accent colour beside the current one.
    override func draw(_ dirtyRect: NSRect) {
        guard let first = entries.first, let last = entries.last else { return }
        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: first.frame.minY, width: 2, height: last.frame.maxY - first.frame.minY).fill()
        if let current, entries.indices.contains(current) {
            NSColor.controlAccentColor.setFill()
            NSRect(x: 0, y: entries[current].frame.minY, width: 2, height: entries[current].frame.height).fill()
        }
    }
}

/// One rail entry: a wrapping 12 pt label that acts as a button.
private final class RailEntry: FlippedView {
    var onPress: (() -> Void)?
    var isCurrent = false { didSet { style() } }
    private let label: NSTextField
    private let title: String

    init(title: String, width: CGFloat, inset: CGFloat) {
        self.title = title
        label = NSTextField(wrappingLabelWithString: title)
        super.init(frame: .zero)
        let padding: CGFloat = 3
        let textWidth = width - inset - 4
        // Measured semibold, the wider look, so the entry keeps its height when it becomes the current one.
        label.font = .systemFont(ofSize: 12, weight: .semibold)
        let height = SettingsUI.height(of: label, width: textWidth)
        label.frame = NSRect(x: inset, y: padding, width: textWidth, height: height)
        label.setAccessibilityElement(false)
        addSubview(label)
        frame.size = NSSize(width: width, height: height + 2 * padding)
        style()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func style() {
        label.font = .systemFont(ofSize: 12, weight: isCurrent ? .semibold : .regular)
        label.textColor = isCurrent ? .labelColor : .secondaryLabelColor
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) { onPress?() }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { title }
    override func accessibilityValue() -> Any? { isCurrent ? "current" : nil }
    override func accessibilityPerformPress() -> Bool {
        onPress?()
        return true
    }
}
