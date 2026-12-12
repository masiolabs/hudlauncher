import Cocoa

// MARK: - HUD panel
/// The HUD's content: sections as columns (Apps, Windows, Shortcuts, Shell), each row key first, and a quiet
/// footer (mark, a one-line hint, an "esc close" button). Used by the HUD window, and drawn as is by Welcome and the
/// Appearance preview, so "the HUD" looks the same wherever it appears.
final class HUDPanelView: NSView {
    /// The footer's hint: how a command runs (a newcomer would press the trigger again instead).
    static let hint = "Press a command's key"

    /// A row was clicked.
    var onAction: ((HUDCommand) -> Void)?
    /// The footer's "esc close" was clicked; nil = the button does nothing and does not react to the mouse
    /// (the Appearance preview).
    var onClose: (() -> Void)?
    /// A view put before a row's cap (Welcome's checkboxes); nil = none. Asked on every `render`.
    var leadingAccessory: ((HUDCommand) -> NSView?)?
    /// Width added in front of every row for `leadingAccessory`.
    var accessoryWidth: CGFloat = 0
    /// Rows that are drawn dimmed (Welcome: unticked starter entries).
    var isDimmed: ((HUDCommand) -> Bool)?
    var showsFooter = true

    private(set) var layoutInfo: HUDLayout?
    private var palette = HUDPalette(Theme.defaultTheme)

    override var isFlipped: Bool { false }

    /// Rebuilds the panel for these commands and colours; returns the panel's size.
    @discardableResult
    func render(items: [HUDCommand], theme: Theme) -> NSSize {
        subviews.forEach { $0.removeFromSuperview() }
        palette = HUDPalette(theme)
        wantsLayer = true
        layer?.backgroundColor = palette.background.cgColor
        layer?.cornerRadius = 14
        layer?.borderWidth = 1
        layer?.borderColor = palette.border.cgColor

        let groups: [(title: String, items: [HUDCommand])] = CommandList.groupOrder.map { group in
            (title: group.title.uppercased(), items: items.filter { $0.type == group.type })
        }
        let capStyle = KeyCapView.Style.hud(theme)
        let capWidths = groups.map { g in
            g.items.map { KeyCapView.width(of: KeyCap.text($0.key), style: capStyle) }.max() ?? 0
        }
        let icons = groups.map { g in g.items.map { icon(for: $0) } }
        let hasIcons = icons.map { list in list.contains { $0 != nil } }
        let widths = groups.enumerated().map { i, g -> CGFloat in
            let names = g.items.map {
                (CommandList.displayName($0.label) as NSString).size(withAttributes: [.font: HUDRowMetrics.nameFont])
                    .width
            }
            return HUDRowMetrics.columnWidth(capWidth: capWidths[i], nameWidth: names.max() ?? 0, icons: hasIcons[i])
                + accessoryWidth
        }
        let footer = showsFooter ? makeFooter() : nil
        let layout = HUDLayout(
            sections: zip(groups, widths).map { (count: $0.items.count, columnWidth: $1) },
            footerWidth: footer?.width ?? 0)
        layoutInfo = layout

        for section in layout.sections {
            let group = groups[section.index]
            let label = NSTextField(
                labelWithAttributedString: NSAttributedString(
                    string: group.title,
                    attributes: [
                        .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold), .foregroundColor: palette.label,
                        .kern: 0.7,
                    ]))
            label.frame = section.labelFrame.offsetBy(dx: HUDRowMetrics.inset + accessoryWidth, dy: 0)
            addSubview(label)
            for (n, (item, frame)) in zip(group.items, section.itemFrames).enumerated() {
                addRow(
                    item, frame: frame, icon: icons[section.index][n], reservesIcon: hasIcons[section.index],
                    capWidth: capWidths[section.index], theme: theme)
            }
        }
        if let footer {
            place(footer, in: layout)
            setFrameSize(NSSize(width: layout.width, height: layout.height))
        } else {
            // Without the footer the rows end `padding` above the bottom: move everything down by what the footer
            // and its gap took, and cut that off.
            let cut = HUDLayout.footerGap + 1 + HUDLayout.footerHeight - HUDLayout.padding
            subviews.forEach { $0.frame.origin.y -= cut }
            setFrameSize(NSSize(width: layout.width, height: layout.height - cut))
        }
        return frame.size
    }

    private func addRow(
        _ item: HUDCommand, frame: CGRect, icon: NSView?, reservesIcon: Bool, capWidth: CGFloat, theme: Theme
    ) {
        var rowFrame = frame
        if let accessory = leadingAccessory?(item) {
            accessory.frame = NSRect(
                x: frame.minX + 2, y: frame.midY - accessory.fittingSize.height / 2, width: accessoryWidth - 4,
                height: accessory.fittingSize.height)
            addSubview(accessory)
        }
        rowFrame.origin.x += accessoryWidth
        rowFrame.size.width -= accessoryWidth
        let row = HUDRowView(
            key: item.key, name: CommandList.displayName(item.label), icon: icon, reservesIcon: reservesIcon,
            capWidth: capWidth, palette: palette, theme: theme)
        row.frame = rowFrame
        row.alphaValue = isDimmed?(item) == true ? 0.4 : 1
        row.action = { [weak self] in
            Log.debug("HUD command clicked: \(item.label)")
            self?.onAction?(item)
        }
        addSubview(row)
    }

    private func icon(for item: HUDCommand) -> NSView? {
        if item.actionType == .window, let command = WindowCommand(rawValue: item.value) {
            return WindowGlyphView(command: command, color: palette.label)
        }
        guard let path = item.resolvedAppPath else { return nil }
        let image = NSWorkspace.shared.icon(forFile: path)
        image.size = NSSize(width: 64, height: 64)
        let view = NSImageView(frame: NSRect(x: 0, y: 0, width: HUDRowMetrics.iconSize, height: HUDRowMetrics.iconSize))
        view.image = image
        view.imageScaling = .scaleProportionallyUpOrDown
        return view
    }

    /// The footer's views, sized but not placed yet, and the width they need in a row.
    private struct Footer {
        static let markSize: CGFloat = 13
        static let markGap: CGFloat = 6
        /// The least room between the hint and the close button.
        static let minGap: CGFloat = 16

        let mark: NSImageView?
        let hint: NSTextField
        let close: HUDCloseButton

        var width: CGFloat {
            HUDRowMetrics.inset + (mark == nil ? 0 : Footer.markSize + Footer.markGap) + hint.frame.width
                + Footer.minGap + close.frame.width + HUDRowMetrics.inset
        }
    }

    private func makeFooter() -> Footer {
        var markView: NSImageView?
        if let mark = AppIcons.mark() {
            let view = NSImageView(image: mark)
            view.contentTintColor = palette.label
            markView = view
        }
        let hint = NSTextField(labelWithString: HUDPanelView.hint)
        hint.font = HUDCloseButton.font; hint.textColor = palette.label
        hint.sizeToFit()
        let close = HUDCloseButton(palette: palette)
        if let onClose {
            close.action = {
                Log.debug("HUD close clicked")
                onClose()
            }
        }
        return Footer(mark: markView, hint: hint, close: close)
    }

    private func place(_ footer: Footer, in layout: HUDLayout) {
        let line = NSView(frame: layout.separatorFrame)
        line.wantsLayer = true
        line.layer?.backgroundColor = palette.line.cgColor
        addSubview(line)
        let f = layout.footerFrame
        var x = f.minX + HUDRowMetrics.inset
        if let mark = footer.mark {
            let size = Footer.markSize
            mark.frame = NSRect(x: x, y: f.midY - size / 2, width: size, height: size)
            addSubview(mark)
            x += size + Footer.markGap
        }
        footer.hint.frame.origin = NSPoint(x: x, y: (f.midY - footer.hint.frame.height / 2).rounded())
        addSubview(footer.hint)
        let close = footer.close
        // The button's own padding sits outside the text, so its text ends where the footer's inset ends.
        close.frame.origin = NSPoint(
            x: f.maxX - HUDRowMetrics.inset - close.frame.width + HUDCloseButton.padding,
            y: (f.midY - close.frame.height / 2).rounded())
        addSubview(close)
    }
}
