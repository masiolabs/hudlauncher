import Cocoa

// MARK: - Welcome window
/// The page a newcomer sees on the first launch (and from the tray's Welcome…): the product's line and a one-line
/// picture of the idea, then three steps whose marks tick only when they are true - Accessibility allowed, the
/// starter set in the HUD (drawn as the HUD itself, a checkbox per row), and the HUD opened once.
final class WelcomeController: NSViewController {
    static let width: CGFloat = 700

    /// The starter entries in the config now (AppController).
    var isInConfig: ((HUDCommand) -> Bool)?
    /// Some command in the config already uses this entry's key.
    var isKeyTaken: ((HUDCommand) -> Bool)?
    /// Adds or removes a starter entry (AppController saves the config).
    var onToggle: ((HUDCommand, Bool) -> Void)?
    var onOpenHelp: (() -> Void)?
    var onOpenDonation: (() -> Void)?
    /// The user clicked Open System Settings: AppController opens the Accessibility pane (no system prompt).
    var onRequestPermission: (() -> Void)?
    /// The first HUD trigger as written in the config ("opt+s"); nil when the config has none.
    private(set) var trigger: String?
    /// The HUD's colours, so the starter set looks like the user's own HUD.
    private(set) var theme = Theme.defaultTheme
    /// The trigger and theme in the config now (AppController); read on every refresh, so Welcome follows a change
    /// made in Settings or in the file while it is open.
    var currentLook: (() -> (trigger: String?, theme: Theme))?
    /// The donation link's label; nil = no donation link (no URL yet).
    var donationTitle: String?

    private var permissionMark: NSImageView!
    private var permissionTitle: NSTextField!
    private var permissionButton: NSButton!
    private var permissionHint: NSTextField!
    private var permissionLink: NSButton!
    private var starterMark: NSImageView!
    private var countLabel: NSTextField!
    private var selectAllButton: NSButton!
    private var deselectAllButton: NSButton!
    private var panel: HUDPanelView!
    private var panelHolder: NSView!
    private var tryMark: NSImageView!
    private var tryTitle: NSTextField!
    private var tryBox: NSView!
    private var tryChangeHint: NSTextField!
    private var pictureBox: NSView!
    private var tryWaiting: [NSView] = []
    private var tryDone: [NSView] = []
    private var doneButton: NSButton!
    private var checkboxes: [String: NSButton] = [:]
    private var permissionTimer: Timer?
    private var allowed: Bool?
    private(set) var tried = false

    private let pad: CGFloat = 28
    private var contentWidth: CGFloat { WelcomeController.width - pad * 2 }

    override func loadView() {
        if let look = currentLook?() { trigger = look.trigger; theme = look.theme }
        let root = FlippedView(frame: NSRect(x: 0, y: 0, width: WelcomeController.width, height: 700))
        view = root
        var y: CGFloat = 22

        // Header: icon, name, the product's line.
        if let icon = NSApp.applicationIconImage {
            let iv = NSImageView(frame: NSRect(x: pad, y: y, width: 44, height: 44))
            iv.image = icon
            root.addSubview(iv)
        }
        let title = SettingsUI.label("Welcome to HUD Launcher", size: 20, weight: .bold)
        title.frame = NSRect(x: pad + 56, y: y + 2, width: contentWidth - 56, height: 25)
        root.addSubview(title)
        let line = SettingsUI.label(
            "One key opens the HUD. One more runs what you need.", size: 13, color: .secondaryLabelColor)
        line.frame = NSRect(x: pad + 56, y: y + 27, width: contentWidth - 56, height: 17)
        root.addSubview(line)
        y += 60

        // The idea in one line: [⌥S] opens the HUD → [S] runs what is on that key → Safari.
        y = addPicture(to: root, y: y) + 18

        // 1 Accessibility
        y = addPermissionStep(to: root, y: y)
        y = addRule(to: root, y: y)

        // 2 The starter set, as the HUD
        y = addStarterStep(to: root, y: y)
        y = addRule(to: root, y: y)

        // 3 Try it
        y = addTryStep(to: root, y: y)
        y = addRule(to: root, y: y + 4) + 2

        // Footer: Open Help, the donation link, the reopen hint, Done.
        let help = SettingsUI.button("Open Help", target: self, action: #selector(openHelp))
        help.sizeToFit()
        help.frame.origin = NSPoint(x: pad, y: y)
        root.addSubview(help)
        var x = pad + help.frame.width + 10
        if let donation = donationTitle {
            let link = linkButton(donation, action: #selector(openDonation))
            link.frame.origin = NSPoint(x: x, y: y + 5)
            root.addSubview(link)
            x += link.frame.width + 10
        }
        let done = SettingsUI.button("Done", target: self, action: #selector(close))
        doneButton = done
        done.frame = NSRect(x: WelcomeController.width - pad - 84, y: y, width: 84, height: 28)
        root.addSubview(done)
        let reopen = SettingsUI.label("Reopen: menu bar icon › Welcome…", size: 11, color: .secondaryLabelColor)
        reopen.alignment = .right
        reopen.frame = NSRect(x: x, y: y + 7, width: done.frame.minX - x - 12, height: 15)
        root.addSubview(reopen)
        y += 28 + 22

        root.setFrameSize(NSSize(width: WelcomeController.width, height: y))
        preferredContentSize = root.frame.size
        refresh()
    }

    // MARK: - Parts

    private func addPicture(to root: NSView, y: CGFloat) -> CGFloat {
        pictureBox = SettingsUI.box()
        pictureBox.frame = NSRect(x: pad, y: y, width: contentWidth, height: 40)
        root.addSubview(pictureBox)
        fillPicture()
        return y + 40
    }

    /// The one-line picture of the idea with the current trigger.
    private func fillPicture() {
        pictureBox.subviews.forEach { $0.removeFromSuperview() }
        var parts: [NSView] = []
        let hero = KeyCapView.Style.system(height: 24)
        // With no trigger the picture still shows the idea, with a cap that says "trigger".
        parts.append(KeyCapView(text: trigger.map(KeyCap.text) ?? "trigger", style: hero))
        parts.append(SettingsUI.label("opens the HUD", size: 12, color: .secondaryLabelColor))
        parts.append(arrow())
        parts.append(KeyCapView(text: "S", style: hero))
        parts.append(SettingsUI.label("runs what is on that key", size: 12, color: .secondaryLabelColor))
        parts.append(arrow())
        if let safari = SettingsUI.appIcon(path: AppCatalog.appURL(for: "Safari")?.path) {
            let iv = NSImageView(frame: NSRect(x: 0, y: 0, width: 16, height: 16))
            iv.image = safari
            parts.append(iv)
        }
        parts.append(SettingsUI.label("Safari", size: 12, weight: .medium))
        for p in parts where p is NSTextField { (p as! NSTextField).sizeToFit() }
        let gap: CGFloat = 9
        let total = parts.reduce(0) { $0 + width(of: $1) } + gap * CGFloat(parts.count - 1)
        var x = (contentWidth - total) / 2
        for p in parts {
            let w = width(of: p), h = height(of: p)
            p.frame = NSRect(x: x, y: (40 - h) / 2, width: w, height: h)
            pictureBox.addSubview(p)
            x += w + gap
        }
    }

    private func width(of v: NSView) -> CGFloat {
        if let cap = v as? KeyCapView { return cap.intrinsicContentSize.width }
        return v.frame.width
    }

    private func height(of v: NSView) -> CGFloat {
        if let cap = v as? KeyCapView { return cap.intrinsicContentSize.height }
        return v.frame.height
    }

    private func arrow() -> NSTextField {
        let a = SettingsUI.label("→", size: 13, color: .tertiaryLabelColor)
        a.sizeToFit()
        return a
    }

    private func addPermissionStep(to root: NSView, y top: CGFloat) -> CGFloat {
        var y = top
        permissionMark = mark(number: 1, at: y, in: root)
        permissionTitle = SettingsUI.label("Allow Accessibility", size: 14, weight: .bold)
        permissionTitle.frame = NSRect(x: pad + 30, y: y + 1, width: contentWidth - 30, height: 18)
        root.addSubview(permissionTitle)
        y += 24
        let text = SettingsUI.wrapping(
            "macOS shows HUD Launcher your keys and mouse buttons only after you allow it. It matches them against "
                + "your bindings and records nothing you type.", size: 12)
        let h = SettingsUI.height(of: text, width: contentWidth - 30)
        text.frame = NSRect(x: pad + 30, y: y, width: contentWidth - 30, height: h)
        root.addSubview(text)
        y += h + 8
        // Not allowed yet: the main button and how it ticks. Allowed: a quiet link only.
        permissionButton = SettingsUI.button("Open System Settings", target: self, action: #selector(openPermission))
        permissionButton.sizeToFit()
        permissionButton.frame.origin = NSPoint(x: pad + 30, y: y)
        root.addSubview(permissionButton)
        permissionHint = SettingsUI.wrapping(
            "Turn on HUD Launcher in Privacy & Security › Accessibility. This step ticks itself.", size: 11,
            color: .secondaryLabelColor)
        let hx = permissionButton.frame.maxX + 12
        permissionHint.frame = NSRect(x: hx, y: y + 1, width: WelcomeController.width - pad - hx, height: 28)
        root.addSubview(permissionHint)
        permissionLink = linkButton("Open System Settings", action: #selector(openPermission))
        permissionLink.frame.origin = NSPoint(x: pad + 30, y: y + 2)
        root.addSubview(permissionLink)
        return y + 30 + 4
    }

    private func addStarterStep(to root: NSView, y top: CGFloat) -> CGFloat {
        var y = top
        starterMark = mark(number: 2, at: y, in: root)
        let title = SettingsUI.label("This is your HUD", size: 14, weight: .bold)
        title.frame = NSRect(x: pad + 30, y: y + 1, width: contentWidth - 30, height: 18)
        root.addSubview(title)
        y += 24
        let text = SettingsUI.wrapping(
            "A starter set on apps and keys every Mac has. Uncheck what you don't want; change keys or add your own "
                + "later in Settings.", size: 12)
        let h = SettingsUI.height(of: text, width: contentWidth - 30)
        text.frame = NSRect(x: pad + 30, y: y, width: contentWidth - 30, height: h)
        root.addSubview(text)
        y += h + 10

        // Bulk actions in a row touching the list they change (design, 2026-12-10): buttons left, from the text's
        // edge; the count right, as the visible result. Keeping two of eleven, or none, takes one or two clicks.
        selectAllButton = smallButton("Select All", action: #selector(tickAllStarters))
        deselectAllButton = smallButton("Deselect All", action: #selector(untickAllStarters))
        place(selectAllButton, alignedLeftAt: pad + 30, inBandAt: y, height: 20)
        place(
            deselectAllButton, alignedLeftAt: selectAllButton.alignmentRect(forFrame: selectAllButton.frame).maxX + 8,
            inBandAt: y, height: 20)
        root.addSubview(selectAllButton)
        root.addSubview(deselectAllButton)
        countLabel = SettingsUI.label("", size: 11, color: .secondaryLabelColor)
        countLabel.alignment = .right
        countLabel.frame = NSRect(x: WelcomeController.width - pad - 140, y: y + 3, width: 140, height: 15)
        root.addSubview(countLabel)
        y += 20 + 8

        panel = HUDPanelView()
        panel.showsFooter = false
        panel.accessoryWidth = 24
        panel.appearance = NSAppearance(named: ThemeColor.isLight(theme.background) ? .aqua : .darkAqua)
        panel.leadingAccessory = { [weak self] item in self?.checkbox(for: item) }
        panel.isDimmed = { [weak self] item in !(self?.isInConfig?(item) ?? false) }
        panel.onAction = { [weak self] item in self?.toggleRow(item) }
        let size = panel.render(items: StarterSet.items, theme: theme)
        // The panel keeps its own width; it is centred in the page, as the real HUD is on the screen.
        panelHolder = FlippedView(frame: NSRect(x: pad, y: y, width: contentWidth, height: size.height))
        panel.frame = NSRect(
            x: max(0, (panelHolder.frame.width - size.width) / 2), y: 0, width: size.width, height: size.height)
        panelHolder.addSubview(panel)
        root.addSubview(panelHolder)
        return y + size.height + 14
    }

    private func addTryStep(to root: NSView, y top: CGFloat) -> CGFloat {
        var y = top
        tryMark = mark(number: 3, at: y, in: root)
        tryTitle = SettingsUI.label("Try it", size: 14, weight: .bold)
        tryTitle.frame = NSRect(x: pad + 30, y: y + 1, width: contentWidth - 30, height: 18)
        root.addSubview(tryTitle)
        y += 26
        tryBox = SettingsUI.box()
        tryBox.frame = NSRect(x: pad + 30, y: y, width: contentWidth - 30, height: 36)
        root.addSubview(tryBox)

        fillTryWaiting()

        // Done: "The HUD opened. Press a letter to run a command, or [esc] to close it."
        var x: CGFloat = 12
        let opened = SettingsUI.label("The HUD opened. Press a letter to run a command, or", size: 13)
        opened.sizeToFit()
        let esc = KeyCapView(text: "esc", style: .system())
        let close = SettingsUI.label("to close it.", size: 13); close.sizeToFit()
        for v in [opened, esc, close] as [NSView] {
            let w = width(of: v), h = height(of: v)
            v.frame = NSRect(x: x, y: (36 - h) / 2, width: w, height: h)
            tryBox.addSubview(v)
            x += w + 7
        }
        tryDone = [opened, esc, close]
        y += 36 + 6
        let change = SettingsUI.label(
            "You can change this key in Settings › General.", size: 11, color: .secondaryLabelColor)
        change.frame = NSRect(x: pad + 30, y: y, width: contentWidth - 30, height: 15)
        root.addSubview(change)
        tryChangeHint = change
        change.isHidden = trigger == nil
        return y + 15 + 10
    }

    /// The waiting line of Try it: "Press [⌥S] (opt+S) in any app." with the current trigger, or, with no trigger,
    /// that there is none and where to add one.
    private func fillTryWaiting() {
        tryWaiting.forEach { $0.removeFromSuperview() }
        var parts: [NSView]
        if let trigger = trigger {
            let press = SettingsUI.label("Press", size: 13); press.sizeToFit()
            let cap = KeyCapView(text: KeyCap.text(trigger), style: .system())
            let words = SettingsUI.label(
                KeyCap.words(trigger).map { "(\($0))" } ?? "", size: 13, color: .secondaryLabelColor)
            words.sizeToFit()
            let rest = SettingsUI.label("in any app.", size: 13); rest.sizeToFit()
            parts = [press, cap, words, rest]
        } else {
            let none = SettingsUI.label("No trigger set: add one in Settings › General.", size: 13); none.sizeToFit()
            parts = [none]
        }
        var x: CGFloat = 12
        for v in parts {
            let w = width(of: v), h = height(of: v)
            v.frame = NSRect(x: x, y: (36 - h) / 2, width: w, height: h)
            tryBox.addSubview(v)
            x += w + 7
        }
        if trigger != nil {
            let wait = SettingsUI.label("Waiting for the HUD to open…", size: 12, color: .secondaryLabelColor)
            wait.sizeToFit()
            wait.frame.origin = NSPoint(
                x: tryBox.frame.width - 12 - wait.frame.width, y: (36 - wait.frame.height) / 2)
            tryBox.addSubview(wait)
            let spinner = NSProgressIndicator(frame: NSRect(x: wait.frame.minX - 20, y: 10, width: 16, height: 16))
            spinner.style = .spinning; spinner.controlSize = .small
            spinner.startAnimation(nil)
            tryBox.addSubview(spinner)
            parts += [wait, spinner]
        }
        tryWaiting = parts
        tryWaiting.forEach { $0.isHidden = tried }
    }

    private func addRule(to root: NSView, y: CGFloat) -> CGFloat {
        let rule = NSBox(frame: NSRect(x: pad, y: y, width: contentWidth, height: 1))
        rule.boxType = .separator
        root.addSubview(rule)
        return y + 1 + 14
    }

    private func mark(number: Int, at y: CGFloat, in root: NSView) -> NSImageView {
        let mark = NSImageView(frame: NSRect(x: pad, y: y, width: 20, height: 20))
        mark.tag = number
        setMark(mark, ticked: false)
        root.addSubview(mark)
        return mark
    }

    private func smallButton(_ title: String, action: Selector) -> NSButton {
        let b = NSButton(title: title, target: self, action: action)
        b.bezelStyle = .rounded
        b.controlSize = .small
        b.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        b.sizeToFit()
        return b
    }

    /// Puts a button so its alignment rect (the visible bezel, not the frame's invisible margins) starts at `x`
    /// and is centred in a band of `height` starting at `y`.
    private func place(_ b: NSButton, alignedLeftAt x: CGFloat, inBandAt y: CGFloat, height: CGFloat) {
        let insets = b.alignmentRectInsets
        let visible = b.frame.height - insets.top - insets.bottom
        b.setFrameOrigin(NSPoint(x: x - insets.left, y: (y + (height - visible) / 2 - insets.top).rounded()))
    }

    private func linkButton(_ title: String, action: Selector) -> NSButton {
        let b = NSButton(title: title, target: self, action: action)
        b.isBordered = false
        b.attributedTitle = NSAttributedString(
            string: title, attributes: [.foregroundColor: NSColor.linkColor, .font: NSFont.systemFont(ofSize: 12)])
        b.sizeToFit()
        return b
    }

    private func checkbox(for item: HUDCommand) -> NSView {
        let check = checkboxes[item.key] ?? NSButton(checkboxWithTitle: "", target: self, action: #selector(toggle(_:)))
        check.setAccessibilityLabel("\(item.label) (\(KeyCap.text(item.key)))")
        let on = isInConfig?(item) ?? false
        check.state = on ? .on : .off
        let taken = !on && (isKeyTaken?(item) ?? false)
        check.isEnabled = !taken
        check.toolTip = taken ? "Another command already uses this key." : nil
        check.identifier = NSUserInterfaceItemIdentifier(item.key)
        check.setFrameSize(NSSize(width: 18, height: 18))
        checkboxes[item.key] = check
        return check
    }

    private func setMark(_ mark: NSImageView, ticked: Bool) {
        let name = ticked ? "checkmark.circle.fill" : "\(mark.tag).circle"
        mark.image = NSImage(systemSymbolName: name, accessibilityDescription: ticked ? "Done" : "Step \(mark.tag)")
        mark.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        mark.contentTintColor = ticked ? .systemGreen : .controlAccentColor
    }

    // MARK: - State

    override func viewDidAppear() {
        super.viewDidAppear()
        permissionTimer?.invalidate()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.refreshPermission()
        }
        refreshPermission()
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        permissionTimer?.invalidate()
        permissionTimer = nil
    }

    /// Re-reads the checkboxes and marks from the config and the permission.
    func refresh() {
        guard isViewLoaded else { return }
        if let look = currentLook?() {
            if look.trigger != trigger {
                trigger = look.trigger
                fillPicture()
                fillTryWaiting()
                tryChangeHint.isHidden = trigger == nil
            }
            theme = look.theme
            panel.appearance = NSAppearance(named: ThemeColor.isLight(theme.background) ? .aqua : .darkAqua)
        }
        panel.render(items: StarterSet.items, theme: theme)
        let count = StarterSet.items.filter { isInConfig?($0) ?? false }.count
        countLabel.stringValue = "\(count) of \(StarterSet.items.count) in your HUD"
        deselectAllButton.isEnabled = count > 0
        selectAllButton.isEnabled = StarterSet.items.contains {
            !(isInConfig?($0) ?? false) && !(isKeyTaken?($0) ?? false)
        }
        setMark(starterMark, ticked: count > 0)
        refreshPermission()
        refreshTry()
    }

    private func refreshPermission() {
        guard isViewLoaded else { return }
        let now = KeyInterceptor.canCreateFilteringTap()
        guard now != allowed else { return }
        allowed = now
        setMark(permissionMark, ticked: now)
        permissionTitle.stringValue = now ? "Accessibility is allowed" : "Allow Accessibility"
        permissionButton.isHidden = now
        permissionHint.isHidden = now
        permissionLink.isHidden = !now
        // Return goes to the step still to do: the permission, then Done.
        permissionButton.keyEquivalent = now ? "" : "\r"
        doneButton.keyEquivalent = now ? "\r" : ""
    }

    private func refreshTry() {
        setMark(tryMark, ticked: tried)
        tryTitle.stringValue = tried ? "It works" : "Try it"
        tryWaiting.forEach { $0.isHidden = tried }
        tryDone.forEach { $0.isHidden = !tried }
    }

    /// The HUD opened while Welcome is shown (AppController).
    func hudOpened() {
        guard !tried else { return }
        tried = true
        if isViewLoaded { refreshTry() }
    }

    @objc private func toggle(_ sender: NSButton) {
        guard let key = sender.identifier?.rawValue, let item = StarterSet.items.first(where: { $0.key == key })
        else { return }
        onToggle?(item, sender.state == .on)
        refresh()
    }

    @objc private func tickAllStarters() { setAll(on: true) }
    @objc private func untickAllStarters() { setAll(on: false) }

    /// Ticks or unticks every starter entry that is not already so; an entry whose key another command uses stays
    /// off (its checkbox is disabled), as with a single click.
    private func setAll(on: Bool) {
        for item in StarterSet.items where (isInConfig?(item) ?? false) != on {
            if on, isKeyTaken?(item) ?? false { continue }
            onToggle?(item, on)
        }
        refresh()
    }

    /// A click on a row of the panel ticks or unticks it, like its checkbox.
    private func toggleRow(_ item: HUDCommand) {
        guard let check = checkboxes[item.key], check.isEnabled else { return }
        check.state = check.state == .on ? .off : .on
        toggle(check)
    }

    @objc private func openPermission() { onRequestPermission?() }
    @objc private func openHelp() { onOpenHelp?() }
    @objc private func openDonation() { onOpenDonation?() }
    @objc private func close() { view.window?.close() }
}
