import Cocoa

// MARK: - Appearance section
/// The HUD's theme: preset cards drawn as small HUDs, the four colours as rows with their hex values, and a live
/// preview of the user's own HUD in these colours. Our windows follow the system's look; there is no setting for it.
final class AppearanceSection: FlippedView {
    let model: SettingsModel

    private var cards: [ThemeCard] = []
    private var wells: [NSColorWell] = []
    private var hexLabels: [NSTextField] = []
    private var marks: [NSTextField] = []
    private let previewHolder = FlippedView()
    private let previewPanel = HUDPanelView()

    init(model: SettingsModel, frame: NSRect) {
        self.model = model
        super.init(frame: frame)
        let pad = SettingsUI.contentInset
        let w = frame.width - pad * 2
        var y = pad

        let title = SettingsUI.label("HUD theme", size: 15, weight: .bold)
        title.frame = NSRect(x: pad, y: y, width: w, height: 20); addSubview(title); y += 22
        let sub = SettingsUI.label(
            "Pick one; the HUD uses it the next time it opens.", size: 12, color: .secondaryLabelColor)
        sub.frame = NSRect(x: pad, y: y, width: w, height: 16); addSubview(sub); y += 26

        let names = ThemePresets.all.map { $0.name } + ["Custom"]
        let gap: CGFloat = 8
        let cardW = floor((w - gap * CGFloat(names.count - 1)) / CGFloat(names.count))
        for (i, name) in names.enumerated() {
            let card = ThemeCard(
                frame: NSRect(x: pad + CGFloat(i) * (cardW + gap), y: y, width: cardW, height: 80), name: name)
            card.onClick = { [weak self] in self?.pick(index: i) }
            addSubview(card); cards.append(card)
        }
        y += 80 + 24

        // Colours on the left, the preview on the right.
        let colorsW: CGFloat = 212
        let colors = SettingsUI.caption("Colors")
        colors.frame = NSRect(x: pad, y: y, width: colorsW, height: 14); addSubview(colors)
        let previewCaption = SettingsUI.caption("Your HUD in these colors")
        previewCaption.frame = NSRect(x: pad + colorsW + 20, y: y, width: w - colorsW - 20, height: 14)
        addSubview(previewCaption)
        y += 20
        let group = SettingsUI.box()
        let rowH: CGFloat = 32
        group.frame = NSRect(x: pad, y: y, width: colorsW, height: rowH * CGFloat(Theme.colorNames.count))
        addSubview(group)
        for (i, c) in Theme.colorNames.enumerated() {
            let ry = CGFloat(i) * rowH
            let well = NSColorWell(frame: NSRect(x: 8, y: ry + 6, width: 32, height: 20))
            well.colorWellStyle = .minimal
            well.target = self; well.action = #selector(colorChanged(_:))
            well.tag = i
            well.setAccessibilityLabel("\(c.name) color")
            group.addSubview(well); wells.append(well)
            let label = SettingsUI.label(c.name, size: 12)
            label.frame = NSRect(x: 48, y: ry + 8, width: 84, height: 16); group.addSubview(label)
            let hex = SettingsUI.label("", size: 11, color: .secondaryLabelColor)
            hex.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
            hex.alignment = .right
            hex.isSelectable = true
            hex.frame = NSRect(x: colorsW - 80, y: ry + 9, width: 72, height: 15); group.addSubview(hex)
            hexLabels.append(hex)
            if i < Theme.colorNames.count - 1 {
                let rule = NSBox(frame: NSRect(x: 8, y: ry + rowH - 1, width: colorsW - 16, height: 1))
                rule.boxType = .separator
                group.addSubview(rule)
            }
        }
        var markY = group.frame.maxY + 4
        for _ in Theme.colorNames {
            let mark = SettingsUI.label("", size: 10, color: .systemRed)
            mark.frame = NSRect(x: pad, y: markY, width: colorsW, height: 14); addSubview(mark); marks.append(mark)
            markY += 0  // shown one at a time; stacked when several (see reload)
        }
        let reset = SettingsUI.button("Reset to Ink", target: self, action: #selector(resetColors))
        reset.controlSize = .small
        reset.sizeToFit()
        reset.frame.origin = NSPoint(x: pad, y: group.frame.maxY + 22)
        addSubview(reset)
        let help = SettingsUI.wrapping(
            "Click a color to change it; the macOS color picker also takes a hex code.", size: 11)
        help.frame = NSRect(
            x: pad, y: reset.frame.maxY + 8, width: colorsW, height: SettingsUI.height(of: help, width: colorsW))
        addSubview(help)

        previewHolder.frame = NSRect(
            x: pad + colorsW + 20, y: y, width: w - colorsW - 20, height: frame.height - y - pad)
        previewHolder.addSubview(previewPanel)
        addSubview(previewHolder)
        reload()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Shows the model's theme: the matching card (or Custom), the colours, red marks for unreadable colours, and
    /// the preview.
    func reload() {
        let theme = model.global.theme
        let match = ThemePresets.match(theme)
        for (i, card) in cards.enumerated() {
            if i < ThemePresets.all.count {
                card.theme = ThemePresets.all[i].theme
                card.isSelected = match?.name == ThemePresets.all[i].name
            } else {
                card.theme = theme
                card.isSelected = match == nil
            }
        }
        var bad: [String] = []
        for (i, c) in Theme.colorNames.enumerated() {
            wells[i].color = NSColor(hex: theme[keyPath: c.key])
            hexLabels[i].stringValue = NSColor(hex: theme[keyPath: c.key]).hexString.uppercased()
            if theme.invalidColors.contains(c.name) { bad.append(c.name) }
        }
        marks.forEach { $0.stringValue = "" }
        if !bad.isEmpty { marks[0].stringValue = "\(bad.joined(separator: ", ")) was not a color in the config" }
        showPreview(theme)
    }

    /// The user's own HUD, scaled to fit beside the colours (the starter set when the HUD is empty).
    private func showPreview(_ theme: Theme) {
        let items = model.entries(.hud).isEmpty ? StarterSet.items : model.entries(.hud)
        let size = previewPanel.render(items: items, theme: theme)
        let avail = previewHolder.frame.size
        let scale = min(1, avail.width / size.width, avail.height / size.height)
        let scaled = NSSize(width: floor(size.width * scale), height: floor(size.height * scale))
        // A container whose bounds are the panel's full size and whose frame is the scaled size draws it smaller.
        previewPanel.frame = NSRect(origin: .zero, size: size)
        let container = previewPanel.superview === previewHolder ? nil : previewPanel.superview
        let box = container ?? FlippedView()
        if container == nil {
            previewPanel.removeFromSuperview()
            box.addSubview(previewPanel)
            previewHolder.addSubview(box)
        }
        box.frame = NSRect(origin: .zero, size: scaled)
        box.bounds = NSRect(origin: .zero, size: size)
        box.setAccessibilityLabel("Your HUD in these colors")
    }

    private func pick(index: Int) {
        guard index < ThemePresets.all.count else { return }  // Custom is shown, not picked
        setTheme(ThemePresets.all[index].theme)
    }

    @objc private func resetColors() { setTheme(Theme.defaultTheme) }

    private func setTheme(_ theme: Theme) {
        model.global.theme = theme
        model.changed()
        reload()
    }

    @objc private func colorChanged(_ sender: NSColorWell) {
        var theme = model.global.theme
        let c = Theme.colorNames[sender.tag]
        theme[keyPath: c.key] = sender.color.hexString
        theme.invalidColors.removeAll { $0 == c.name }
        model.global.theme = theme
        model.changed(immediate: false)  // the picker sends a stream of changes while dragging
        reload()
    }
}

// MARK: - Theme card
/// A theme drawn as a small HUD (a section label and three rows: cap and name) with its name under it.
private final class ThemeCard: FlippedView {
    var onClick: (() -> Void)?
    var theme = Theme.defaultTheme { didSet { needsDisplay = true } }
    var isSelected = false { didSet { needsDisplay = true; setAccessibilitySelected(isSelected) } }
    let name: String

    init(frame: NSRect, name: String) {
        self.name = name
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Theme \(name)")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func draw(_ dirtyRect: NSRect) {
        let outer = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 9, yRadius: 9)
        NSColor.controlBackgroundColor.setFill(); outer.fill()
        (isSelected ? NSColor.controlAccentColor : NSColor.separatorColor).setStroke()
        outer.lineWidth = isSelected ? 2 : 1; outer.stroke()

        let preview = NSRect(x: 6, y: 6, width: bounds.width - 12, height: 50)
        let palette = HUDPalette(theme)
        let custom = name == "Custom" && ThemePresets.match(theme) != nil
        let p = NSBezierPath(roundedRect: preview, xRadius: 6, yRadius: 6)
        if custom {
            // Custom while a preset is in use: an empty dashed frame, "your colors".
            NSColor.tertiaryLabelColor.setStroke()
            p.setLineDash([3, 2], count: 2, phase: 0); p.lineWidth = 1; p.stroke()
            draw(
                "your colors", at: NSPoint(x: preview.midX, y: preview.midY - 6), size: 9, color: .tertiaryLabelColor,
                center: true)
        } else {
            palette.background.setFill(); p.fill()
            palette.border.setStroke(); p.lineWidth = 1; p.stroke()
            draw(
                "APPS", at: NSPoint(x: preview.minX + 7, y: preview.minY + 4), size: 6, color: palette.label,
                weight: .semibold)
            for (i, row) in [("F", "Finder"), ("S", "Safari"), ("T", "Terminal")].enumerated() {
                let ry = preview.minY + 14 + CGFloat(i) * 11
                let cap = NSRect(x: preview.minX + 7, y: ry, width: 9, height: 9)
                let capPath = NSBezierPath(roundedRect: cap, xRadius: 2, yRadius: 2)
                palette.key.withAlphaComponent(0.12).setFill(); capPath.fill()
                palette.key.withAlphaComponent(0.45).setStroke(); capPath.lineWidth = 0.6; capPath.stroke()
                draw(
                    row.0, at: NSPoint(x: cap.midX, y: ry + 0.5), size: 6, color: palette.key, weight: .bold,
                    center: true)
                draw(row.1, at: NSPoint(x: cap.maxX + 4, y: ry), size: 7, color: palette.text, weight: .medium)
            }
        }
        let label = NSAttributedString(
            string: (isSelected ? "✓ " : "") + name,
            attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: isSelected ? .semibold : .regular),
                .foregroundColor: NSColor.labelColor,
            ])
        let ls = label.size()
        label.draw(at: NSPoint(x: bounds.midX - ls.width / 2, y: 60))
    }

    private func draw(
        _ text: String, at point: NSPoint, size: CGFloat, color: NSColor, weight: NSFont.Weight = .regular,
        center: Bool = false
    ) {
        let s = NSAttributedString(
            string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
        let w = center ? s.size().width / 2 : 0
        s.draw(at: NSPoint(x: point.x - w, y: point.y))
    }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }

    override func accessibilityPerformPress() -> Bool { onClick?(); return true }
}
