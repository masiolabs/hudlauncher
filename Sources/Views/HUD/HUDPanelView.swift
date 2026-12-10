import Cocoa

// MARK: - HUD panel
/// The HUD's content: sections as columns (Apps, Windows, Shortcuts, Shell), each row key first, and a quiet
/// footer (mark, name, esc close). Used by the HUD window, and drawn as is by Welcome and the Appearance preview,
/// so "the HUD" looks the same wherever it appears.
final class HUDPanelView: NSView {
    /// A row was clicked.
    var onAction: ((HUDCommand) -> Void)?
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
        let layout = HUDLayout(sections: zip(groups, widths).map { (count: $0.items.count, columnWidth: $1) })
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
        if showsFooter {
            addFooter(layout)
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

    private func addFooter(_ layout: HUDLayout) {
        let line = NSView(frame: layout.separatorFrame)
        line.wantsLayer = true
        line.layer?.backgroundColor = palette.line.cgColor
        addSubview(line)
        let f = layout.footerFrame
        let footerFont = NSFont.systemFont(ofSize: 11, weight: .medium)
        var x = f.minX + HUDRowMetrics.inset
        if let mark = AppIcons.mark() {
            let markView = NSImageView(image: mark)
            markView.contentTintColor = palette.label
            markView.frame = NSRect(x: x, y: f.midY - 6.5, width: 13, height: 13)
            addSubview(markView)
            x += 13 + 6
        }
        let name = NSTextField(labelWithString: "HUD Launcher")
        name.font = footerFont; name.textColor = palette.label
        name.sizeToFit()
        name.frame.origin = NSPoint(x: x, y: (f.midY - name.frame.height / 2).rounded())
        addSubview(name)

        let close = NSTextField(labelWithString: "close")
        close.font = footerFont; close.textColor = palette.label
        close.sizeToFit()
        close.frame.origin = NSPoint(
            x: f.maxX - HUDRowMetrics.inset - close.frame.width, y: (f.midY - close.frame.height / 2).rounded())
        addSubview(close)
        var escStyle = KeyCapView.Style.hud(Theme.defaultTheme)
        escStyle.font = .systemFont(ofSize: 10, weight: .semibold)
        escStyle.height = 16; escStyle.minWidth = 20; escStyle.padding = 4; escStyle.radius = 4
        escStyle.text = palette.label
        escStyle.fill = palette.label.withAlphaComponent(0.10)
        escStyle.border = palette.label.withAlphaComponent(0.35)
        let esc = KeyCapView(text: "esc", style: escStyle)
        let size = esc.intrinsicContentSize
        esc.frame = NSRect(
            x: close.frame.minX - 5 - size.width, y: (f.midY - size.height / 2).rounded(), width: size.width,
            height: size.height)
        addSubview(esc)
    }
}
