import Cocoa
import ApplicationServices

// MARK: - General section
/// The HUD triggers (up to BindingRules.maxTriggers, keys and mouse buttons in one list), what can be a trigger,
/// and the Accessibility status.
final class GeneralSection: FlippedView {
    let model: SettingsModel
    weak var recorder: KeyInterceptor? { didSet { triggerFields.forEach { $0.recorder = recorder } } }

    private var triggerFields: [HotkeyField] = []
    private var dynamicViews: [NSView] = []
    /// The trigger group and its rows, laid out again when a row's message line comes or goes.
    private let triggerGroup = SettingsUI.box()
    private var triggerRows: [(field: HotkeyField, remove: NSButton, rule: NSBox?)] = []
    private var triggerFooter: [NSView] = []
    /// Everything under the trigger group, moved as one when the group's height changes.
    private let below = FlippedView()
    private var triggersTop: CGFloat = 0
    private let accessibilityLabel = SettingsUI.label("", weight: .semibold)
    private let accessibilityDot: NSView = {
        let v = NSView()
        v.wantsLayer = true
        v.layer?.cornerRadius = 5
        return v
    }()
    private let openSettingsButton = SettingsUI.button("Open System Settings", target: nil, action: nil)
    /// Width of a trigger's hotkey field (with its Record button); the row's Remove sits 8 pt to its right.
    private static let triggerFieldWidth: CGFloat = 420

    init(model: SettingsModel, frame: NSRect) {
        self.model = model
        super.init(frame: frame)
        rebuild()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// One piece of a line in the trigger rules: words or a key cap.
    private enum Piece { case text(String), cap(String) }

    /// Lays the section out again from the model (triggers added, removed or moved elsewhere).
    func rebuild() {
        triggerFields.forEach { $0.cancelRecording() }
        dynamicViews.forEach { $0.removeFromSuperview() }
        triggerGroup.subviews.forEach { $0.removeFromSuperview() }
        below.subviews.forEach { $0.removeFromSuperview() }
        triggerFields = []; dynamicViews = []; triggerRows = []; triggerFooter = []
        let pad = SettingsUI.contentInset
        let w = frame.width - pad * 2
        var y = pad

        func add(_ v: NSView, height: CGFloat, x: CGFloat = 0, width: CGFloat? = nil, gap: CGFloat = 6) {
            v.frame = NSRect(x: pad + x, y: y, width: width ?? w - x, height: height)
            addSubview(v); dynamicViews.append(v)
            y += height + gap
        }

        add(SettingsUI.label("Open the HUD", size: 15, weight: .bold), height: 20, gap: 4)
        add(
            line(
                [
                    .text("Any of these opens the HUD from any app. Pressing it again, or"), .cap("esc"),
                    .text(", closes it."),
                ],
                size: 12, color: .secondaryLabelColor), height: 20, gap: 14)
        add(SettingsUI.caption("Triggers · \(model.global.triggers.count) of \(BindingRules.maxTriggers)"), height: 14)

        // The triggers: one group, a compact row each (the field with Record, then Remove), then Add trigger.
        let fieldWidth = min(GeneralSection.triggerFieldWidth, w - 24 - 100)
        for (i, text) in model.global.triggers.enumerated() {
            let field = HotkeyField(
                frame: NSRect(x: 12, y: 0, width: fieldWidth, height: HotkeyField.height),
                accessibilityName: "HUD trigger \(i + 1)", wide: true)
            field.recorder = recorder
            field.allowsClear = false  // the row's Remove removes the trigger
            field.refusalRules = { BindingRules.triggerRefusal }
            field.conflict = { [weak self] hotkey in self?.model.triggerConflict(hotkey, except: .trigger(i)) }
            field.notArmed = { [weak self] in self?.model.notArmedReason(.trigger(i)) }
            field.onChange = { [weak self] value in
                guard let self = self, self.model.global.triggers.indices.contains(i) else { return }
                self.model.global.triggers[i] = value
                self.model.changed()
            }
            field.setValue(text)
            field.onHintChange = { [weak self] in self?.layoutTriggers() }
            triggerGroup.addSubview(field)
            triggerFields.append(field)
            let remove = SettingsUI.destructiveButton("Remove", target: self, action: #selector(removeTrigger(_:)))
            remove.tag = i
            remove.setAccessibilityLabel("Remove HUD trigger \(i + 1)")
            triggerGroup.addSubview(remove)
            var rule: NSBox?
            if i < model.global.triggers.count - 1 {
                let r = NSBox()
                r.boxType = .separator
                triggerGroup.addSubview(r)
                rule = r
            }
            triggerRows.append((field, remove, rule))
        }
        if model.global.triggers.count < BindingRules.maxTriggers {
            let addButton = NSButton(title: "+ Add trigger", target: self, action: #selector(addTrigger))
            addButton.isBordered = false
            addButton.attributedTitle = NSAttributedString(
                string: "+ Add trigger",
                attributes: [.foregroundColor: NSColor.linkColor, .font: NSFont.systemFont(ofSize: 12)])
            addButton.sizeToFit()
            addButton.tag = 1
            triggerGroup.addSubview(addButton)
            triggerFooter.append(addButton)
        }
        let takes = SettingsUI.label(
            "Record takes a key combo or a mouse button.", size: 11, color: .secondaryLabelColor)
        takes.alignment = .right
        takes.tag = 2
        triggerGroup.addSubview(takes)
        triggerFooter.append(takes)
        addSubview(triggerGroup); dynamicViews.append(triggerGroup)
        addSubview(below); dynamicViews.append(below)
        triggersTop = y

        // Everything under the triggers goes into `below`, from its own top.
        var by: CGFloat = 0
        func addBelow(_ v: NSView, height: CGFloat, gap: CGFloat = 6) {
            v.frame = NSRect(x: 0, y: by, width: w, height: height)
            below.addSubview(v)
            by += height + gap
        }

        // What can be a trigger: one rounded table, Works and Doesn't side by side, a line per pair of rows.
        addBelow(SettingsUI.caption("What can be a trigger"), height: 14, gap: 8)
        let works: [[Piece]] = [
            [.text("Anything with"), .cap("⌘"), .cap("⌥"), .cap("⌃"), .text("or"), .cap("⇧")],
            [.cap("F1"), .text("to"), .cap("F20"), .text("alone")],
            [.text("Right"), .cap("⌘"), .text("or right"), .cap("⌥"), .text("alone, fires on release")],
            [.text("Mouse buttons 3 and up, or a key macOS has no name for")],
        ]
        let doesnt: [[Piece]] = [
            [
                .text(
                    "A letter, digit, Space, Return, Tab, arrow, Home, End or Page Up/Down alone: you could no longer type it"
                )
            ],
            [.cap("esc"), .text(", and left"), .cap("⌘"), .cap("⌥"), .cap("⌃"), .cap("⇧"), .text("alone")],
            [.text("Left and right mouse buttons, media keys")],
        ]
        let table = SettingsUI.box()
        let cell: CGFloat = 12
        let colW = (w - cell * 4) / 2
        var ty: CGFloat = 10
        for (c, (title, symbol, color)) in [
            ("Works", "checkmark", NSColor.systemGreen), ("Doesn't", "xmark", NSColor.systemRed),
        ].enumerated() {
            let x = cell + CGFloat(c) * (colW + cell * 2)
            let head = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil)!)
            head.contentTintColor = color
            head.frame = NSRect(x: x, y: ty + 1, width: 12, height: 12)
            table.addSubview(head)
            let headLabel = SettingsUI.label(title, size: 12, weight: .semibold)
            headLabel.frame = NSRect(x: x + 16, y: ty, width: colW - 16, height: 16)
            table.addSubview(headLabel)
        }
        ty += 16 + 9
        for row in 0..<max(works.count, doesnt.count) {
            let rule = NSBox(frame: NSRect(x: 0, y: ty - 1, width: w, height: 1))
            rule.boxType = .separator
            table.addSubview(rule)
            var rowHeight: CGFloat = 0
            for (c, lines) in [works, doesnt].enumerated() where row < lines.count {
                let v = line(lines[row], size: 12, color: .labelColor, width: colW)
                v.frame.origin = NSPoint(x: cell + CGFloat(c) * (colW + cell * 2), y: ty + 6)
                table.addSubview(v)
                rowHeight = max(rowHeight, v.frame.height)
            }
            ty += rowHeight + 12
        }
        let divider = NSBox(frame: NSRect(x: cell * 2 + colW, y: 0, width: 1, height: ty))
        divider.boxType = .separator
        table.addSubview(divider)
        addBelow(table, height: ty, gap: 22)

        // The permission: one status row.
        addBelow(SettingsUI.caption("Permission"), height: 14, gap: 6)
        let status = SettingsUI.box()
        status.addSubview(accessibilityDot)
        accessibilityDot.frame = NSRect(x: 12, y: 15, width: 10, height: 10)
        accessibilityLabel.frame = NSRect(x: 30, y: 7, width: w - 240, height: 17)
        status.addSubview(accessibilityLabel)
        let need = SettingsUI.label(
            "Needed to see keys and mouse buttons in other apps.", size: 11, color: .secondaryLabelColor)
        need.frame = NSRect(x: 30, y: 24, width: w - 240, height: 15)
        status.addSubview(need)
        openSettingsButton.sizeToFit()
        openSettingsButton.frame = NSRect(
            x: w - 12 - openSettingsButton.frame.width, y: 9, width: openSettingsButton.frame.width, height: 28)
        openSettingsButton.target = self; openSettingsButton.action = #selector(openAccessibility)
        status.addSubview(openSettingsButton)
        addBelow(status, height: 46)
        below.frame = NSRect(x: pad, y: 0, width: w, height: by)
        layoutTriggers()
        refreshAccessibility()
    }

    /// Places the trigger rows (each as tall as its message line needs), the group, and what is under it.
    private func layoutTriggers() {
        let pad = SettingsUI.contentInset
        let w = frame.width - pad * 2
        var rowY: CGFloat = 8
        for row in triggerRows {
            let h = row.field.fittingHeight
            row.field.frame = NSRect(x: 12, y: rowY, width: row.field.frame.width, height: h)
            row.remove.frame = NSRect(
                x: row.field.frame.maxX + 8, y: rowY - 1, width: max(80, row.remove.frame.width), height: 30)
            rowY += h + 6
            if let rule = row.rule {
                rule.frame = NSRect(x: 12, y: rowY - 3, width: w - 24, height: 1)
                rowY += 3
            }
        }
        let footerY = rowY + (triggerRows.isEmpty ? 0 : 2)
        for v in triggerFooter {
            if v.tag == 1 {
                v.frame.origin = NSPoint(x: 12, y: footerY)
            } else {
                v.frame = NSRect(x: w - 12 - 300, y: footerY + 2, width: 300, height: 15)
            }
        }
        triggerGroup.frame = NSRect(x: pad, y: triggersTop, width: w, height: footerY + 26)
        below.frame.origin.y = triggerGroup.frame.maxY + 22
    }

    /// A line of words and key caps, wrapping onto more lines when it is wider than `width`.
    private func line(_ pieces: [Piece], size: CGFloat, color: NSColor, width: CGFloat? = nil) -> NSView {
        let maxW = width ?? (frame.width - SettingsUI.contentInset * 2)
        let font = NSFont.systemFont(ofSize: size)
        let space = (" " as NSString).size(withAttributes: [.font: font]).width
        let v = FlippedView()
        var x: CGFloat = 0, y: CGFloat = 0
        let lineH: CGFloat = 20
        /// Places a piece `w` wide; `gap` is the space before it (none at a line start).
        func place(_ view: NSView, _ w: CGFloat, _ h: CGFloat, gap: CGFloat, inset: CGFloat = 0) {
            if x > 0 && x + gap + w > maxW { x = 0; y += lineH } else if x > 0 { x += gap }
            view.frame = NSRect(x: x - inset, y: y + (lineH - h) / 2, width: w + inset * 2, height: h)
            v.addSubview(view)
            x += w
        }
        for piece in pieces {
            switch piece {
            case .cap(let text):
                let cap = KeyCapView(text: text, style: .system(height: 18))
                let s = cap.intrinsicContentSize
                place(cap, s.width, s.height, gap: space)
            case .text(let text):
                // As many words as fit go into one label, so words keep the font's own spacing; a long sentence
                // wraps between words like text. Punctuation sticks to what is before it.
                func width(_ s: String) -> CGFloat { ceil((s as NSString).size(withAttributes: [.font: font]).width) }
                var words = text.split(separator: " ").map(String.init)
                while !words.isEmpty {
                    let sticks = words[0].hasPrefix(",") || words[0].hasPrefix(".") || words[0].hasPrefix(":")
                    let gap: CGFloat = sticks ? 0 : space
                    let room = x > 0 ? maxW - x - gap : maxW
                    var run = words[0]
                    var taken = 1
                    while taken < words.count, width(run + " " + words[taken]) <= room {
                        run += " " + words[taken]; taken += 1
                    }
                    let l = SettingsUI.label(run, size: size, color: color)
                    place(l, width(run), ceil(font.boundingRectForFont.height), gap: gap, inset: 2)
                    words.removeFirst(taken)
                }
            }
        }
        v.frame.size = NSSize(width: maxW, height: y + lineH)
        return v
    }

    func refreshAccessibility() {
        // AXIsProcessTrusted() stays cached after a revoke; creating a tap is the reliable check.
        let allowed = KeyInterceptor.canCreateFilteringTap()
        accessibilityLabel.stringValue =
            allowed ? "Accessibility is allowed" : "Accessibility is not allowed: triggers cannot work"
        accessibilityLabel.textColor = .labelColor
        accessibilityDot.layer?.backgroundColor = (allowed ? NSColor.systemGreen : NSColor.systemRed).cgColor
    }

    @objc private func addTrigger() {
        model.global.triggers.append("")
        rebuild()
        triggerFields.last?.startRecording()
    }

    /// Remove asks first ("Remove trigger ⌥S?"); a row with nothing recorded goes at once.
    @objc private func removeTrigger(_ sender: NSButton) {
        let index = sender.tag
        guard model.global.triggers.indices.contains(index) else { return }
        let text = model.global.triggers[index]
        guard !text.isEmpty, let window = window else {
            remove(at: index)
            return
        }
        let others = model.global.triggers.enumerated().filter { $0.offset != index }.map(\.element)
        let words = GeneralSection.removeTriggerText(text, others: others)
        let alert = NSAlert()
        alert.messageText = words.title
        alert.informativeText = words.info
        alert.addButton(withTitle: "Remove").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            self?.remove(at: index)
        }
    }

    /// What Remove asks before removing the trigger `text`. When no other trigger that can be read is left, it
    /// warns that the HUD can no longer be opened; removing stays allowed (global keys keep working).
    static func removeTriggerText(_ text: String, others: [String]) -> (title: String, info: String) {
        let title = "Remove trigger \(Hotkey(text) != nil ? KeyCap.text(text) : text)?"
        guard others.contains(where: { Hotkey($0) != nil }) else {
            return (
                title,
                "This is the last trigger: without one, the HUD cannot be opened once you save. Global keys keep "
                    + "working. Add a trigger here to bring the HUD back."
            )
        }
        return (title, "It no longer opens the HUD once you save.")
    }

    private func remove(at index: Int) {
        guard model.global.triggers.indices.contains(index) else { return }
        model.global.triggers.remove(at: index)
        model.changed()
        rebuild()
    }

    @objc private func openAccessibility() {
        if let url = AppPaths.accessibilitySettings {
            NSWorkspace.shared.open(url)
        }
    }
}
