import Cocoa

// MARK: - Commands section
/// HUD commands or global keys: a list and the form of the selected entry beside it. Every change is saved at once.
///
/// HUD commands come in four tabs, the HUD's columns (Apps, Windows, Shortcuts, Shell): each tab lists its own
/// commands and adds its own type at the foot of the list. One search field searches all of them; while it holds
/// text no tab is selected and the matches are listed grouped like the HUD. Global keys are one grouped list whose
/// `+` offers the four actions. A command's type is fixed when it is added: the form has no type switch.
final class CommandsSection: FlippedView, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate,
    NSTextFieldDelegate
{
    let kind: SettingsModel.Kind
    let model: SettingsModel
    weak var recorder: KeyInterceptor? {
        didSet { keyField.recorder = recorder; actionEditor.recorder = recorder }
    }

    /// A Help recipe an empty view links to (Settings switches to Help and scrolls there).
    var onOpenHelpAnchor: ((String) -> Void)?
    static let globalKeysRecipeAnchor = "jump-between-windows-by-direction"

    /// The HUD commands tab used last while the app runs; Settings opens on it again.
    private static var lastHUDTab: ActionType?

    private enum Row { case header(String, Int), entry(CommandRow) }
    private var rows: [Row] = []
    /// Index of the selected entry in the model's array, -1 for none.
    private var selected = -1
    /// The HUD commands tab shown (ignored while searching and for global keys).
    private var tab: ActionType = .app
    /// The width of every key cap in the list: the widest one shown, so the names line up as in the HUD.
    private var capWidth: CGFloat = 24

    private let search = NSSearchField()
    private let tabs = NSSegmentedControl()
    private let addMenuButton = NSButton()
    private let addRowButton = NSButton()
    private let scroll = NSScrollView()
    private let table = NSTableView()
    /// What the list shows when it has nothing (an empty tab, no global keys): one view instead of list and form.
    private let emptyView = FlippedView()

    private let editor = FlippedView()
    private let placeholder = SettingsUI.label("Select a command.", color: .secondaryLabelColor)
    // Global keys: a header with the entry's icon, name and what it does.
    private let headIcon = NSImageView()
    private let headTitle = SettingsUI.label("", size: 15, weight: .bold)
    private let headSubtitle = SettingsUI.label("", size: 11, color: .secondaryLabelColor)
    /// HUD commands: "In the HUD", the command's row as the HUD draws it, is the form's header.
    private let previewCaption = SettingsUI.caption("In the HUD")
    private let preview = FlippedView()
    private var actionEditor: ActionEditor!
    private let nameCaption = SettingsUI.caption("Name")
    private let nameField = NSTextField()
    private var keyCaption: NSTextField!
    private var keyField: HotkeyField!
    private let deleteButton = NSButton()
    private let deleteRule = NSBox()
    private var editorViews: [NSView] = []

    private static let listWidth: CGFloat = 270
    private static let rowHeight: CGFloat = 30
    /// A row in a list where some row has a detail: the name, and the detail under it.
    private static let twoLineRowHeight: CGFloat = 40
    /// True when a listed entry has a detail: then every row of the list has two lines.
    private var twoLines = false

    init(kind: SettingsModel.Kind, model: SettingsModel, frame: NSRect) {
        self.kind = kind
        self.model = model
        super.init(frame: frame)
        let pad = SettingsUI.contentInset
        let listWidth = Self.listWidth
        let topBar: CGFloat = 34

        search.placeholderString = kind == .hud ? "Search all commands" : "Search"
        search.delegate = self
        search.setAccessibilityLabel(kind == .hud ? "Search HUD commands" : "Search global keys")
        addSubview(search)

        let listTop = pad + topBar
        let footer: CGFloat = kind == .hud ? 30 : 0
        switch kind {
        case .hud:
            tabs.segmentCount = CommandList.tabs.count
            tabs.trackingMode = .selectOne
            tabs.target = self; tabs.action = #selector(tabClicked)
            tabs.setAccessibilityLabel("Command type")
            tabs.frame.origin = NSPoint(x: pad, y: pad)
            addSubview(tabs)
            search.frame = NSRect(x: frame.width - pad - 190, y: pad, width: 190, height: 26)
            addRowButton.isBordered = false
            addRowButton.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)
            addRowButton.imagePosition = .imageLeading
            addRowButton.contentTintColor = .controlAccentColor
            addRowButton.target = self; addRowButton.action = #selector(addInTab)
            addSubview(addRowButton)
        case .global:
            search.frame = NSRect(x: pad, y: pad, width: listWidth - 36, height: 26)
            addMenuButton.frame = NSRect(x: pad + listWidth - 30, y: pad - 1, width: 30, height: 28)
            addMenuButton.bezelStyle = .rounded
            addMenuButton.image = NSImage(systemSymbolName: "plus", accessibilityDescription: "Add")
            addMenuButton.target = self; addMenuButton.action = #selector(showAddMenu(_:))
            addMenuButton.setAccessibilityLabel("Add global key")
            addSubview(addMenuButton)
        }

        scroll.frame = NSRect(x: pad, y: listTop, width: listWidth, height: frame.height - listTop - pad - footer)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true  // a scroller only when the list scrolls
        scroll.borderType = .bezelBorder
        table.identifier = NSUserInterfaceItemIdentifier(kind == .hud ? "commandsTable" : "globalTable")
        table.headerView = nil
        table.style = .plain
        table.intercellSpacing = NSSize(width: 0, height: 0)
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("entry"))
        column.width = scroll.contentSize.width - 4
        table.addTableColumn(column)
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.dataSource = self; table.delegate = self
        table.setAccessibilityLabel(kind == .hud ? "HUD commands" : "Global keys")
        scroll.documentView = table
        addSubview(scroll)
        addRowButton.frame = NSRect(x: pad, y: scroll.frame.maxY + 6, width: listWidth, height: 20)
        addRowButton.alignment = .left

        let editorX = pad + listWidth + 24
        let editorTop = kind == .hud ? listTop : pad
        editor.frame = NSRect(
            x: editorX, y: editorTop, width: frame.width - editorX - pad, height: frame.height - editorTop - pad)
        addSubview(editor)
        buildEditor()
        emptyView.frame = NSRect(x: 0, y: kind == .hud ? listTop : 0, width: frame.width, height: frame.height)
        emptyView.frame.size.height = frame.height - emptyView.frame.minY
        emptyView.isHidden = true
        addSubview(emptyView)

        if kind == .hud {
            tab = CommandList.initialTab(items: model.items, lastUsed: Self.lastHUDTab)
            selected = CommandList.rows(items: model.items, tab: tab).first?.index ?? -1
        } else {
            selected = model.globalCommands.isEmpty ? -1 : 0
        }
        reloadList()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: - Empty views
    /// One centred view: a symbol, a title, what this kind of command is, an Add button and a Help recipe link.
    private func showEmpty(
        symbol: String, title: String, text: String, button: String, action: Selector, recipe: String,
        anchor: String
    ) {
        emptyView.subviews.forEach { $0.removeFromSuperview() }
        let width = emptyView.bounds.width
        let w = min(width - 80, 460)
        let x = (width - w) / 2
        var y = max(40, emptyView.bounds.height / 2 - 130)
        let icon = NSImageView(frame: NSRect(x: width / 2 - 14, y: y, width: 28, height: 28))
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 22, weight: .light)
        icon.contentTintColor = .secondaryLabelColor
        emptyView.addSubview(icon)
        y += 38
        let titleLabel = SettingsUI.label(title, size: 14, weight: .bold)
        titleLabel.alignment = .center
        titleLabel.frame = NSRect(x: x, y: y, width: w, height: 18)
        emptyView.addSubview(titleLabel)
        y += 24
        let body = SettingsUI.wrapping(text, size: 12)
        body.alignment = .center
        let h = SettingsUI.height(of: body, width: w)
        body.frame = NSRect(x: x, y: y, width: w, height: h)
        emptyView.addSubview(body)
        y += h + 14
        let add = SettingsUI.button(button, target: self, action: action)
        add.keyEquivalent = "\r"
        add.sizeToFit()
        add.frame.origin = NSPoint(x: (width - add.frame.width) / 2, y: y)
        add.setAccessibilityLabel(button)
        emptyView.addSubview(add)
        y += add.frame.height + 16
        let lead = SettingsUI.label("See the recipe", size: 11, color: .secondaryLabelColor)
        lead.sizeToFit()
        let link = LinkButton(title: recipe, size: 11) { [weak self] in self?.onOpenHelpAnchor?(anchor) }
        let tail = SettingsUI.label("in Help.", size: 11, color: .secondaryLabelColor)
        tail.sizeToFit()
        let gap: CGFloat = 3
        let total = lead.frame.width + link.frame.width + tail.frame.width + gap * 2
        var lx = (width - total) / 2
        for v in [lead, link, tail] as [NSView] {
            v.frame.origin = NSPoint(x: lx, y: y + (v === link ? -1 : 0))
            emptyView.addSubview(v)
            lx += v.frame.width + gap
        }
    }

    private func showEmptyTab(_ type: ActionType) {
        switch type {
        case .app:
            showEmpty(
                symbol: "app.dashed", title: "No apps yet",
                text: "An app command opens an app, or brings it forward if it is already running. "
                    + "The HUD shows the Apps section once it has a command.",
                button: "Add an app", action: #selector(addInTab), recipe: "Switch to an app in one press",
                anchor: "switch-to-an-app-in-one-press")
        case .window:
            showEmpty(
                symbol: "macwindow", title: "No window commands yet",
                text: "A window command moves the window in front: to a half of the screen, to full size, to "
                    + "another display. It can also move focus to a neighbor window. The HUD shows the Windows "
                    + "section once it has a command.",
                button: "Add a window command", action: #selector(addInTab), recipe: "Put two windows side by side",
                anchor: "put-two-windows-side-by-side")
        case .keys:
            showEmpty(
                symbol: "keyboard", title: "No shortcuts yet",
                text: "A shortcut presses a key combination for you, so you no longer need to remember it. "
                    + "The HUD shows the Shortcuts section once it has a command.",
                button: "Add a shortcut", action: #selector(addInTab), recipe: "A shortcut you never remember",
                anchor: "a-shortcut-you-never-remember")
        case .shell:
            showEmpty(
                symbol: "terminal", title: "No shell commands yet",
                text: "A shell command runs a line in your login shell, like Terminal, without opening it. "
                    + "The HUD shows the Shell section once it has a command.",
                button: "Add a shell command", action: #selector(addInTab),
                recipe: "Run a command without opening Terminal", anchor: "run-a-command-without-opening-terminal")
        }
    }

    private func showEmptyGlobal() {
        showEmpty(
            symbol: "globe", title: "No global keys yet",
            text: "A global key runs a command from any app, without opening the HUD. Good for things you do all "
                + "the time and know by heart, like moving focus between windows.",
            button: "Add a global key", action: #selector(showAddMenu(_:)),
            recipe: "Jump between windows by direction", anchor: Self.globalKeysRecipeAnchor)
    }

    // MARK: - Editor layout
    private func buildEditor() {
        let w = editor.frame.width
        placeholder.frame = NSRect(x: 0, y: 40, width: w, height: 18)
        editor.addSubview(placeholder)

        headIcon.frame = NSRect(x: 0, y: 0, width: 32, height: 32)
        headIcon.contentTintColor = .secondaryLabelColor
        headTitle.frame = NSRect(x: 42, y: 0, width: w - 42, height: 20)
        headSubtitle.frame = NSRect(x: 42, y: 20, width: w - 42, height: 14)
        previewCaption.frame = NSRect(x: 0, y: 0, width: w, height: 14)
        preview.frame = NSRect(x: 0, y: 18, width: 10, height: 30)
        preview.wantsLayer = true
        preview.layer?.cornerRadius = 8
        preview.setAccessibilityLabel("In the HUD")

        actionEditor = ActionEditor(width: w)
        actionEditor.entry = { [weak self] in self?.current() }
        actionEditor.update = { [weak self] e, immediate in self?.write(e, immediate: immediate) }
        actionEditor.onLayoutChange = { [weak self] in self?.layoutEditor() }
        actionEditor.onMovedToShell = { [weak self] in self?.movedToShell() }

        nameField.delegate = self
        nameField.setAccessibilityLabel(kind == .hud ? "Name in the HUD" : "Name")
        nameField.placeholderString = kind == .hud ? "Shown in the HUD" : "Shown in this list"

        keyCaption = SettingsUI.caption(kind == .hud ? "Key in the HUD" : "Global key")
        keyField = HotkeyField(
            frame: NSRect(x: 0, y: 0, width: w, height: HotkeyField.height),
            accessibilityName: kind == .hud ? "HUD command key" : "Global key", wide: true)
        switch kind {
        case .hud:
            keyField.refusalRules = { [weak self] in
                let triggers = self?.model.global.triggers.compactMap { Hotkey($0) } ?? []
                return { BindingRules.itemKeyRefusal($0, triggers: triggers) }
            }
            keyField.conflict = { [weak self] hotkey in
                guard let self = self else { return nil }
                return self.model.itemConflict(hotkey, except: self.selected)
            }
            keyField.notArmed = { [weak self] in
                guard let self = self else { return nil }
                return self.model.notArmedReason(.hudItem(self.selected))
            }
            keyField.restingHint = "A single letter is fine here: it only works while the HUD is open."
        case .global:
            keyField.refusalRules = { BindingRules.triggerRefusal }
            keyField.conflict = { [weak self] hotkey in
                guard let self = self else { return nil }
                return self.model.triggerConflict(hotkey, except: .globalCommand(self.selected))
            }
            keyField.notArmed = { [weak self] in
                guard let self = self else { return nil }
                return self.model.notArmedReason(.globalCommand(self.selected))
            }
            keyField.restingHint = "Same rules as the HUD triggers: no lone letters, see General."
        }
        keyField.onChange = { [weak self] value in
            guard let self = self, var e = self.current() else { return }
            e.key = value
            self.write(e, immediate: true)
        }

        // Delete is a standard button with a red title, bottom left under a hairline; it asks before deleting.
        let deleteTitle = kind == .hud ? "Delete command…" : "Delete global key…"
        deleteButton.bezelStyle = .rounded
        deleteButton.attributedTitle = NSAttributedString(
            string: deleteTitle,
            attributes: [.foregroundColor: NSColor.systemRed, .font: NSFont.systemFont(ofSize: 13)])
        deleteButton.sizeToFit()
        deleteButton.frame.origin = NSPoint(x: 0, y: editor.frame.height - deleteButton.frame.height)
        deleteButton.target = self; deleteButton.action = #selector(deleteEntry)
        deleteButton.setAccessibilityLabel(kind == .hud ? "Delete command" : "Delete global key")
        deleteRule.boxType = .separator
        deleteRule.frame = NSRect(x: 0, y: deleteButton.frame.minY - 10, width: w, height: 1)

        editorViews =
            [actionEditor, nameCaption, nameField, keyCaption, keyField, deleteButton, deleteRule]
            + (kind == .hud ? [previewCaption, preview] : [headIcon, headTitle, headSubtitle])
        editorViews.forEach(editor.addSubview)
    }

    /// Places the form top-down: the header (In the HUD, or the global key's head), what makes the command, its
    /// name, its key. The action pane's height follows the type and what it shows.
    private func layoutEditor() {
        let w = editor.frame.width
        var y: CGFloat = kind == .hud ? 60 : 48
        actionEditor.frame.origin = NSPoint(x: 0, y: y)
        y += actionEditor.contentHeight + 16
        nameCaption.frame = NSRect(x: 0, y: y, width: w, height: 14)
        nameField.frame = NSRect(x: 0, y: y + 18, width: w, height: 24)
        y += 56
        keyCaption.frame = NSRect(x: 0, y: y, width: w, height: 14)
        keyField.frame.origin = NSPoint(x: 0, y: y + 16)
    }

    // MARK: - Data
    private func current() -> HUDCommand? {
        let list = model.entries(kind)
        return list.indices.contains(selected) ? list[selected] : nil
    }

    private var searching: Bool { !search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func write(_ e: HUDCommand, immediate: Bool) {
        let previousLabel = current()?.label
        model.set(kind, at: selected, e)
        model.changed(immediate: immediate)
        rebuildRows(keepFocus: true)
        showHead(e)
        // The action editor may rename the entry (an app picked, a window command chosen): show it, unless the user
        // has typed something else into the name field.
        if nameField.stringValue != e.label, nameField.currentEditor() == nil || nameField.stringValue == previousLabel
        {
            nameField.stringValue = e.label
        }
    }

    /// The rows the list shows now: a tab's own commands, or (searching, global keys) groups with headers.
    private func buildRows() -> [Row] {
        let source = model.entries(kind)
        if kind == .hud, !searching {
            return CommandList.rows(items: source, tab: tab).map { Row.entry($0) }
        }
        var result: [Row] = []
        for group in CommandList.groups(items: source, search: search.stringValue) {
            result.append(.header(group.title, group.rows.count))
            result += group.rows.map { Row.entry($0) }
        }
        return result
    }

    private var entryRows: [CommandRow] {
        rows.compactMap {
            if case .entry(let r) = $0 { return r }; return nil
        }
    }

    /// Rebuilds the list from the model (after a search, a tab change, an add, a delete, or a change made elsewhere).
    func reloadList() {
        let source = model.entries(kind)
        if !source.indices.contains(selected) { selected = -1 }
        rows = buildRows()
        twoLines = entryRows.contains { CommandList.detail($0) != nil }
        // Keep the selection when it is listed, else select the first listed entry.
        if !entryRows.contains(where: { $0.index == selected }) { selected = entryRows.first?.index ?? -1 }
        updateTabs()
        updateCapWidth()
        table.reloadData()
        selectRowOfSelected()
        showEditor()

        let emptyTab = kind == .hud && !searching && entryRows.isEmpty
        let emptyGlobal = kind == .global && source.isEmpty
        emptyView.isHidden = !(emptyTab || emptyGlobal)
        if emptyTab { showEmptyTab(tab) }
        if emptyGlobal { showEmptyGlobal() }
        for v in [scroll, editor] as [NSView] { v.isHidden = emptyTab || emptyGlobal }
        addRowButton.isHidden = emptyTab || searching
        search.isHidden = emptyGlobal
        addMenuButton.isHidden = emptyGlobal
    }

    /// The same rows again after an edit; the field being typed in keeps focus.
    private func rebuildRows(keepFocus: Bool) {
        let editing = window?.firstResponder
        rows = buildRows()
        twoLines = entryRows.contains { CommandList.detail($0) != nil }
        updateTabs()
        updateCapWidth()
        table.reloadData()
        selectRowOfSelected()
        if keepFocus, let editing = editing, window?.firstResponder !== editing { window?.makeFirstResponder(editing) }
    }

    private func selectRowOfSelected() {
        if let r = rows.firstIndex(where: {
            if case .entry(let e) = $0 { return e.index == selected }; return false
        }) {
            table.selectRowIndexes(IndexSet(integer: r), byExtendingSelection: false)
            table.scrollRowToVisible(r)
        } else {
            table.deselectAll(nil)
        }
    }

    /// Tab labels with their counts; no tab selected while searching.
    private func updateTabs() {
        guard kind == .hud else { return }
        let counts = CommandList.counts(items: model.items)
        for (i, type) in CommandList.tabs.enumerated() {
            tabs.setLabel("\(type.groupTitle)  \(counts[type] ?? 0)", forSegment: i)
            tabs.setWidth(0, forSegment: i)
        }
        tabs.sizeToFit()
        tabs.selectedSegment = searching ? -1 : (CommandList.tabs.firstIndex(of: tab) ?? 0)
        addRowButton.title = " " + addTitle(tab)
        addRowButton.attributedTitle = NSAttributedString(
            string: " " + addTitle(tab),
            attributes: [.foregroundColor: NSColor.controlAccentColor, .font: NSFont.systemFont(ofSize: 12)])
        addRowButton.setAccessibilityLabel(addTitle(tab))
        addRowButton.isHidden = searching
    }

    private func addTitle(_ type: ActionType) -> String {
        switch type {
        case .app: return "Add app"
        case .window: return "Add window command"
        case .keys: return "Add shortcut"
        case .shell: return "Add shell command"
        }
    }

    private func updateCapWidth() {
        let style = KeyCapView.Style.system()
        let widest = entryRows.map { KeyCapView.width(of: Self.capText($0.key), style: style) }.max() ?? 24
        capWidth = min(88, widest)
    }

    fileprivate static func capText(_ key: String) -> String { key.isEmpty ? "—" : KeyCap.text(key) }

    private func showEditor() {
        guard let e = current() else {
            editorViews.forEach { $0.isHidden = true }
            placeholder.isHidden = false
            return
        }
        placeholder.isHidden = true
        editorViews.forEach { $0.isHidden = false }
        showHead(e)
        if nameField.stringValue != e.label { nameField.stringValue = e.label }
        keyField.setValue(e.key)
        // An entry of an unknown type is read only: its name and key cannot be changed here.
        let known = e.actionType != nil
        nameField.isEditable = known
        nameField.isEnabled = known
        keyField.isReadOnly = !known
        actionEditor.reload()
        layoutEditor()
    }

    private func showHead(_ e: HUDCommand) {
        switch kind {
        case .hud:
            showPreview(e)
        case .global:
            if e.actionType == .window, let command = WindowCommand(rawValue: e.value) {
                headIcon.image = WindowGlyphView.image(command, size: NSSize(width: 32, height: 24))
            } else {
                headIcon.image = SettingsUI.appIcon(path: e.resolvedAppPath) ?? SettingsUI.typeIcon(e.type)
            }
            headTitle.stringValue = CommandList.displayName(e.label)
            let action: String
            switch e.actionType {
            case .keys?: action = "Presses keys"
            case .shell?: action = "Runs a shell command"
            case .window?:
                action = WindowCommand(rawValue: e.value)?.focusDirection == nil ? "Moves a window" : "Focuses a window"
            case .app?: action = "Opens an app"
            case nil: action = "Type «\(e.type)» not known"
            }
            headSubtitle.stringValue = "\(action), from any app"
        }
    }

    /// The row as the HUD draws it, on the HUD's background, as wide as it needs.
    private func showPreview(_ e: HUDCommand) {
        preview.subviews.forEach { $0.removeFromSuperview() }
        let theme = model.global.theme
        let palette = HUDPalette(theme)
        preview.layer?.backgroundColor = palette.background.cgColor
        let capStyle = KeyCapView.Style.hud(theme)
        let capText = e.key.isEmpty ? "?" : KeyCap.text(e.key)
        let capWidth = KeyCapView.width(of: capText, style: capStyle)
        var icon: NSView?
        if e.actionType == .window, let command = WindowCommand(rawValue: e.value) {
            icon = WindowGlyphView(command: command, color: palette.label)
        } else if let image = SettingsUI.appIcon(path: e.resolvedAppPath) {
            let iv = NSImageView(frame: NSRect(x: 0, y: 0, width: 16, height: 16))
            iv.image = image
            icon = iv
        }
        let name = CommandList.displayName(e.label)
        let nameWidth = (name as NSString).size(withAttributes: [.font: HUDRowMetrics.nameFont]).width
        let rowWidth = min(
            editor.frame.width,
            HUDRowMetrics.inset + capWidth + HUDRowMetrics.gap
                + (icon == nil ? 0 : HUDRowMetrics.iconSize + HUDRowMetrics.gap)
                + ceil(nameWidth) + HUDRowMetrics.trailing)
        let row = HUDRowView(
            key: e.key.isEmpty ? "?" : e.key, name: name, icon: icon, reservesIcon: icon != nil, capWidth: capWidth,
            palette: palette, theme: theme)
        row.frame = NSRect(x: 0, y: 1, width: rowWidth, height: 28)
        preview.addSubview(row)
        preview.frame.size.width = rowWidth + 2
    }

    // MARK: - Actions
    @objc private func tabClicked() {
        let i = tabs.selectedSegment
        guard CommandList.tabs.indices.contains(i) else { return }
        stopRecording()
        window?.makeFirstResponder(nil)
        search.stringValue = ""
        tab = CommandList.tabs[i]
        Self.lastHUDTab = tab
        selected = CommandList.rows(items: model.items, tab: tab).first?.index ?? -1
        reloadList()
    }

    /// Adds a command of the shown tab's type (HUD commands).
    @objc private func addInTab() { add(tab) }

    /// Global keys: `+` (or the empty view's button) offers the four actions.
    @objc private func showAddMenu(_ sender: NSButton) {
        let menu = NSMenu()
        for type in [ActionType.app, .keys, .shell, .window] {
            let item = NSMenuItem(title: type.title, action: #selector(addFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = type.rawValue
            item.image = SettingsUI.typeIcon(type.rawValue)
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
    }

    @objc private func addFromMenu(_ item: NSMenuItem) {
        guard let raw = item.representedObject as? String, let type = ActionType(rawValue: raw) else { return }
        add(type)
    }

    private func add(_ type: ActionType) {
        stopRecording()
        search.stringValue = ""
        if kind == .hud { tab = type; Self.lastHUDTab = type }
        model.append(kind, CommandList.newEntry(type))
        selected = model.entries(kind).count - 1
        model.changed()
        reloadList()
        if type == .app || type == .shell {
            actionEditor.focusFirstField()
        } else {
            window?.makeFirstResponder(nameField)
            nameField.currentEditor()?.selectAll(nil)
        }
    }

    /// An Open app command became a shell command: show it in its new tab.
    private func movedToShell() {
        if kind == .hud { tab = .shell; Self.lastHUDTab = .shell }
        search.stringValue = ""
        reloadList()
    }

    @objc private func deleteEntry() {
        guard let e = current(), let window = window else { return }
        let alert = NSAlert()
        alert.messageText = "Delete «\(CommandList.displayName(e.label))»?"
        alert.informativeText = kind == .hud ? "The command disappears from the HUD." : "The global key stops working."
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        alert.buttons.first?.hasDestructiveAction = true
        let index = selected
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self = self, response == .alertFirstButtonReturn else { return }
            self.stopRecording()
            // The neighbour in the same list takes the selection.
            let listed = self.entryRows.map(\.index)
            let position = listed.firstIndex(of: index) ?? 0
            self.model.remove(self.kind, at: index)
            self.model.changed()
            let remaining = listed.filter { $0 != index }.map { $0 > index ? $0 - 1 : $0 }
            self.selected = remaining.isEmpty ? -1 : remaining[min(position, remaining.count - 1)]
            self.reloadList()
        }
    }

    func stopRecording() {
        keyField.cancelRecording()
        actionEditor.stopRecording()
    }

    // MARK: - Name and search typing
    func controlTextDidChange(_ obj: Notification) {
        if (obj.object as? NSSearchField) === search {
            if !searching, kind == .hud, let e = current(), let type = e.actionType {
                tab = type  // cleared: back to the tab of the selected command
            }
            reloadList()
        } else if (obj.object as? NSTextField) === nameField, var e = current() {
            e.label = nameField.stringValue
            write(e, immediate: false)
        }
    }

    // MARK: - Table
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
        if case .header = rows[row] { return true }
        return false
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        if case .header = rows[row] { return 24 }
        return twoLines ? Self.twoLineRowHeight : Self.rowHeight
    }

    /// The selected command stays marked in the accent colour while its form has the focus (a grey, unemphasized
    /// selection was too faint to see).
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { EmphasizedRowView() }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        if case .entry = rows[row] { return true }
        return false
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] {
        case .header(let title, let count):
            let l = SettingsUI.label(
                "\(title.uppercased()) · \(count)", size: 10, weight: .bold, color: .secondaryLabelColor)
            let v = NSView()
            l.frame = NSRect(x: 8, y: 4, width: 240, height: 14)
            v.addSubview(l)
            return v
        case .entry(let r):
            // The visible width: with a legacy (always shown) scroller the column can be wider than what is seen.
            let column = tableView.tableColumns.first?.width ?? tableView.bounds.width
            var visible = tableView.enclosingScrollView?.contentView.bounds.width ?? column
            if let scroll = tableView.enclosingScrollView, let scroller = scroll.verticalScroller, !scroller.isHidden {
                visible = min(visible, scroller.frame.minX - scroll.contentView.frame.minX)
            }
            // A row carries its type symbol only in a mixed list (search results, global keys).
            let mixed = kind == .global || searching
            return EntryRowView(
                row: r, width: min(column, visible), height: twoLines ? Self.twoLineRowHeight : Self.rowHeight,
                capWidth: capWidth, mixed: mixed)
        }
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let r = table.selectedRow
        guard r >= 0, case .entry(let entry) = rows[r] else { return }
        if entry.index != selected {
            stopRecording()
            window?.makeFirstResponder(nil)  // ends editing of the name / command of the previous entry
            selected = entry.index
            showEditor()
        }
    }
}

// MARK: - Row view
/// A list row whose selection is always drawn emphasized, whoever has the focus.
private final class EmphasizedRowView: NSTableRowView {
    override var isEmphasized: Bool {
        get { true }
        set {}
    }
}

// MARK: - Entry row
/// One list row, as the HUD reads: the key cap, the app icon or window picture, the name; under the name what it
/// does not say (a window command's title, the keys a shortcut presses, the start of a shell line, the only text
/// that may be cut).
private final class EntryRowView: NSTableCellView {
    private let name: NSTextField
    private let detail: NSTextField?
    private let icon: NSImageView?

    init(row: CommandRow, width: CGFloat, height: CGFloat, capWidth: CGFloat, mixed: Bool) {
        let keyText = CommandsSection.capText(row.key)
        name = SettingsUI.label(CommandList.displayName(row.label), size: 13)
        let detailText = CommandList.detail(row)
        detail = detailText.map {
            SettingsUI.label($0, size: 11, color: .secondaryLabelColor)
        }
        let type = ActionType(rawValue: row.type)
        var image: NSImage?
        var iconSize = NSSize(width: 18, height: 18)
        if type == .window, let command = WindowCommand(rawValue: row.value) {
            image = WindowGlyphView.image(command)
            iconSize = NSSize(width: 20, height: 15)
        } else if let app = SettingsUI.appIcon(path: row.iconPath) {
            image = app
        } else if type == .app || mixed {
            image = SettingsUI.typeIcon(row.type)
            iconSize = NSSize(width: 16, height: 16)
        }
        icon = image.map { img in
            let v = NSImageView()
            v.image = img
            v.imageScaling = .scaleProportionallyUpOrDown
            v.contentTintColor = .secondaryLabelColor
            v.frame.size = iconSize
            return v
        }
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))

        let key = KeyCapView(text: keyText, style: .system())
        key.minimumWidth = capWidth
        let keyWidth = min(capWidth, max(capWidth, key.intrinsicContentSize.width))
        key.frame = NSRect(x: 8, y: (height - 20) / 2, width: keyWidth, height: 20)
        addSubview(key)
        var x = key.frame.maxX + 8
        if let icon = icon {
            icon.frame.origin = NSPoint(x: x + (20 - icon.frame.width) / 2, y: (height - icon.frame.height) / 2)
            addSubview(icon)
            x += 20 + 8
        }
        // One line: the name in the middle. Two lines: the name above, the detail under it; only a long shell
        // line is cut (in the middle, so its end stays readable too).
        let room = width - 8 - x
        let twoLines = height > 30
        name.lineBreakMode = .byTruncatingTail
        name.frame = NSRect(x: x, y: twoLines ? 19 : (height - 18) / 2, width: room, height: 18)
        if let detail = detail, twoLines {
            if type == .shell { detail.font = .monospacedSystemFont(ofSize: 10.5, weight: .regular) }
            detail.lineBreakMode = type == .shell ? .byTruncatingMiddle : .byTruncatingTail
            detail.frame = NSRect(x: x, y: 4, width: room, height: 15)
            addSubview(detail)
        }
        addSubview(name)
        setAccessibilityElement(true)
        setAccessibilityRole(.row)
        setAccessibilityLabel(
            [CommandList.displayName(row.label), detailText, keyText].compactMap { $0 }.joined(separator: ", "))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// On a selected (emphasized) row the text and pictures turn white, as in any macOS list.
    override var backgroundStyle: NSView.BackgroundStyle {
        didSet {
            let emphasized = backgroundStyle == .emphasized
            name.textColor = emphasized ? .alternateSelectedControlTextColor : .labelColor
            detail?.textColor = emphasized ? .alternateSelectedControlTextColor : .secondaryLabelColor
            if let icon = icon, icon.image?.isTemplate == true {
                icon.contentTintColor = emphasized ? .alternateSelectedControlTextColor : .secondaryLabelColor
            }
        }
    }
}

// MARK: - Link button
/// A borderless text button in the link colour, for a link inside a sentence.
final class LinkButton: NSButton {
    private let handler: () -> Void

    init(title: String, size: CGFloat, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(frame: .zero)
        isBordered = false
        attributedTitle = NSAttributedString(
            string: title, attributes: [.foregroundColor: NSColor.linkColor, .font: NSFont.systemFont(ofSize: size)])
        target = self
        action = #selector(clicked)
        sizeToFit()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func clicked() { handler() }
}
