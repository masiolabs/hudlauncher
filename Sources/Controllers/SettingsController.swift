import Cocoa

// MARK: - Settings view controller
/// The Settings window: a sidebar (General, HUD commands, Global keys, Appearance, Help, Reveal config file) and the
/// selected section. Changes stay in the window (a draft in `model`) until Save writes them through `onSave`;
/// Discard returns to the last save, and closing with unsaved changes asks which.
final class SettingsController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate {
    let model = SettingsModel()
    /// Writes the config (AppController writes the file and pushes it to the interceptor); returns why it failed.
    var onSave: ((SettingsModel.Snapshot) -> String?)?
    /// Opens the Welcome window again (Help's button).
    var onOpenWelcome: (() -> Void)?

    /// The event tap that records hotkeys (set by AppController).
    weak var recorder: KeyInterceptor? {
        didSet {
            recorder?.onRecordEvent = { [weak self] id, event in
                self?.allHotkeyFields().forEach { $0.handle(id: id, event: event) }
            }
            general?.recorder = recorder; hudCommands?.recorder = recorder; globalKeys?.recorder = recorder
        }
    }

    static let size = NSSize(width: 900, height: 600)
    private static let sidebarWidth: CGFloat = 200
    enum Section: Int, CaseIterable { case general, hud, global, appearance, help }
    private static let sectionTitles = ["General", "HUD commands", "Global keys", "Appearance", "Help"]
    private static let sectionSymbols = [
        "gearshape", "square.grid.3x3", "globe", "paintpalette", "questionmark.circle",
    ]

    private let sidebar = NSTableView()
    private let content = FlippedView()
    private let banner = SettingsUI.box(color: .systemOrange)
    private let bannerText = SettingsUI.wrapping("", size: 12, color: .labelColor)
    private var general: GeneralSection!
    private var hudCommands: CommandsSection!
    private var globalKeys: CommandsSection!
    private var appearance: AppearanceSection!
    /// Built once: its text does not depend on the config.
    private var help: HelpSection!
    /// Why the last save failed; empty while saves work (in place, so nothing the user types in moves).
    private let saveStatus = SettingsUI.wrapping("", size: 11, color: .systemRed)
    private var saveButton: NSButton!
    private var discardButton: NSButton!
    /// "Config changed on disk" with Reload and Keep mine, shown while `diskConfig` waits.
    private let diskBar = SettingsUI.box(color: .systemOrange)
    /// A config read from disk that differs from the last save while the window holds unsaved changes.
    private var diskConfig: (snapshot: SettingsModel.Snapshot, problems: [String])?

    // MARK: - Loading
    /// Puts a freshly read config into the window (first open, or the file changed on disk).
    func load(global: GlobalConfig, items: [HUDCommand], globalCommands: [GlobalKey], problems: [String]) {
        stopRecording()  // before the model changes under the field that records
        model.load(global: global, items: items, globalCommands: globalCommands, problems: problems)
        diskConfig = nil
        guard isViewLoaded else { return }
        reloadSections()
        updateFoot()
    }

    /// A config read from disk while Settings is open: loaded when nothing is unsaved, ignored when it is what was
    /// last saved, else kept aside behind the "Config changed on disk" bar.
    func configRead(_ snapshot: SettingsModel.Snapshot, problems: [String]) {
        if !model.isDirty {
            load(
                global: snapshot.global, items: snapshot.items, globalCommands: snapshot.globalCommands,
                problems: problems)
        } else if model.isSaved(snapshot) {
            diskConfig = nil
            updateFoot()
        } else {
            diskConfig = (snapshot, problems)
            updateFoot()
        }
    }

    override func loadView() {
        let root = FlippedView(frame: NSRect(origin: .zero, size: SettingsController.size))
        view = root
        model.onChange = { [weak self] immediate in self?.changed(immediate: immediate) }
        model.onOtherSectionsChanged = { [weak self] in
            self?.reloadSections(keepCommandEditors: true)
            self?.changed(immediate: true)  // the freed hotkey is a change of its own
        }

        let side = NSVisualEffectView(
            frame: NSRect(x: 0, y: 0, width: SettingsController.sidebarWidth, height: root.frame.height))
        side.material = .sidebar; side.blendingMode = .behindWindow; side.state = .followsWindowActiveState
        root.addSubview(side)

        let sideScroll = NSScrollView(frame: NSRect(x: 0, y: 12, width: SettingsController.sidebarWidth, height: 200))
        sideScroll.drawsBackground = false
        sidebar.style = .sourceList
        sidebar.headerView = nil
        sidebar.backgroundColor = .clear
        sidebar.rowHeight = 28
        sidebar.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("section")))
        sidebar.dataSource = self; sidebar.delegate = self
        sidebar.setAccessibilityLabel("Sections")
        sideScroll.documentView = sidebar
        root.addSubview(sideScroll)

        saveStatus.setAccessibilityLabel("Save status")
        root.addSubview(saveStatus)
        buildFoot(in: root)
        let reveal = SettingsUI.button("Reveal config file", target: self, action: #selector(revealConfig))
        reveal.frame = NSRect(x: 12, y: root.frame.height - 48, width: SettingsController.sidebarWidth - 24, height: 28)
        root.addSubview(reveal)

        content.frame = NSRect(
            x: SettingsController.sidebarWidth, y: 0,
            width: root.frame.width - SettingsController.sidebarWidth, height: root.frame.height)
        root.addSubview(content)
        bannerText.setAccessibilityLabel("Config problems")
        banner.addSubview(bannerText)
        let bannerReveal = SettingsUI.button("Reveal config file", target: self, action: #selector(revealConfig))
        bannerReveal.controlSize = .small
        bannerReveal.tag = 77
        banner.addSubview(bannerReveal)
        content.addSubview(banner)

        reloadSections()
        sidebar.selectRowIndexes(IndexSet(integer: Section.hud.rawValue), byExtendingSelection: false)
        showSection(.hud)
    }

    /// Selects a section (the tray's Help opens Settings on Help).
    func select(_ section: Section) {
        guard isViewLoaded else { return }
        sidebar.selectRowIndexes(IndexSet(integer: section.rawValue), byExtendingSelection: false)
        showSection(section)
        if section == .help { help.scrollToTop() }
    }

    /// Re-reads the Accessibility permission for General (polled while Settings is open).
    func refreshAccessibility() {
        guard isViewLoaded, !general.isHidden else { return }
        general.refreshAccessibility()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        general?.refreshAccessibility()
    }

    /// Builds the sections anew from the model, under the problems banner when there are problems.
    private func reloadSections(keepCommandEditors: Bool = false) {
        let selectedSection = Section(rawValue: sidebar.selectedRow) ?? .hud
        let top = layoutBanner()
        let frame = NSRect(x: 0, y: top, width: content.frame.width, height: content.frame.height - top)
        if keepCommandEditors, let hud = hudCommands, let glob = globalKeys, hud.frame == frame {
            // A hotkey moved by "Use anyway": refresh in place so the field that is being committed survives.
            hud.reloadList(); glob.reloadList(); general.rebuild(); appearance.reload()
        } else {
            [general, hudCommands, globalKeys, appearance].compactMap { $0 as NSView? }.forEach {
                $0.removeFromSuperview()
            }
            general = GeneralSection(model: model, frame: frame)
            hudCommands = CommandsSection(kind: .hud, model: model, frame: frame)
            globalKeys = CommandsSection(kind: .global, model: model, frame: frame)
            for section in [hudCommands, globalKeys] {
                section?.onOpenHelpAnchor = { [weak self] anchor in
                    self?.select(.help)
                    self?.help.scroll(toAnchor: anchor)
                }
            }
            appearance = AppearanceSection(model: model, frame: frame)
            for s in [general, hudCommands, globalKeys, appearance] as [NSView] { content.addSubview(s) }
            general.recorder = recorder; hudCommands.recorder = recorder; globalKeys.recorder = recorder
        }
        if help == nil || help.frame != frame {
            help?.removeFromSuperview()
            help = HelpSection(frame: frame)
            help.onOpenWelcome = { [weak self] in self?.onOpenWelcome?() }
            content.addSubview(help)
        }
        sidebar.reloadData()
        sidebar.selectRowIndexes(IndexSet(integer: selectedSection.rawValue), byExtendingSelection: false)
        showSection(selectedSection)
    }

    /// The banner's words for the problems of the last read, nil when there is nothing to say. A file that is not
    /// JSON is told on its own: nothing of it was read, so the counts of the other problems do not apply.
    static func bannerText(problems: [String], colorProblems: Int, unknownTypes: Int) -> String? {
        if let notJSON = problems.first(where: { $0.hasPrefix(ConfigStore.notJSONPrefix) }) {
            let line = notJSON.range(of: #"line \d+"#, options: .regularExpression).map { " (\(notJSON[$0]))" } ?? ""
            return "The config file is not valid JSON\(line): the last good config is in use. "
                + "Fix the file; your next save in Settings replaces it, and the broken file is kept as a backup."
        }
        var lines: [String] = []
        let entryProblems = max(0, problems.count - colorProblems)
        if entryProblems > 0 {
            lines.append(
                entryProblems == 1
                    ? "1 entry in the config could not be read and was skipped."
                    : "\(entryProblems) entries in the config could not be read and were skipped.")
        }
        if colorProblems > 0 { lines.append("Some theme colors were not colors; see Appearance.") }
        if !lines.isEmpty { lines.append("The file as it was is kept as a backup when Settings first saves.") }
        if unknownTypes > 0 {
            lines.append(
                unknownTypes == 1
                    ? "1 entry has a type this version does not know: its key does nothing, and it is kept as it is."
                    : "\(unknownTypes) entries have a type this version does not know: their keys do nothing, and "
                        + "they are kept as they are.")
        }
        return lines.isEmpty ? nil : lines.joined(separator: " ")
    }

    /// Shows the problems of the last read above the sections; returns where the sections start.
    private func layoutBanner() -> CGFloat {
        let unknown = (model.items.map(\.type) + model.globalCommands.map(\.type))
            .filter { ActionType(rawValue: $0) == nil }
        guard
            let text = SettingsController.bannerText(
                problems: model.problems, colorProblems: model.global.theme.invalidColors.count,
                unknownTypes: unknown.count)
        else { banner.isHidden = true; return 0 }
        banner.isHidden = false
        bannerText.stringValue = text
        bannerText.toolTip = (model.problems + Set(unknown).sorted().map { "Type «\($0)» is not known" })
            .joined(separator: "\n")
        let pad = SettingsUI.contentInset
        let w = content.frame.width - pad * 2
        let textHeight = SettingsUI.height(of: bannerText, width: w - 170)
        let h = max(40, textHeight + 20)
        banner.frame = NSRect(x: pad, y: 14, width: w, height: h)
        bannerText.frame = NSRect(x: 12, y: 10, width: w - 170, height: textHeight)
        banner.viewWithTag(77)?.frame = NSRect(x: w - 150, y: (h - 24) / 2, width: 140, height: 24)
        return 14 + h
    }

    private func showSection(_ section: Section) {
        general.isHidden = section != .general
        hudCommands.isHidden = section != .hud
        globalKeys.isHidden = section != .global
        appearance.isHidden = section != .appearance
        help.isHidden = section != .help
        if section == .help { help.focusText() }
        if section == .general { general.refreshAccessibility() }
    }

    // MARK: - Saving
    private func changed(immediate: Bool) {
        sidebar.reloadData(forRowIndexes: IndexSet(integersIn: 1...2), columnIndexes: IndexSet(integer: 0))
        updateFoot()
    }

    /// True while the window holds changes not written to the config.
    var hasUnsavedChanges: Bool { model.isDirty }

    /// Writes the draft; true when it was written (a failure is shown under the sidebar and the changes stay).
    @discardableResult
    func save() -> Bool {
        var failure: String?
        do {
            try model.save { snapshot in
                if let failed = onSave?(snapshot) { failure = failed; throw SaveFailed() }
            }
            diskConfig = nil  // what the window wrote is now the file
        } catch {}
        saveFailed(failure)
        updateFoot()
        return failure == nil
    }
    private struct SaveFailed: Error {}

    @objc private func saveClicked() {
        view.window?.makeFirstResponder(nil)  // a field being edited commits first
        save()
    }

    @objc private func discardClicked() {
        view.window?.makeFirstResponder(nil)
        guard model.isDirty, let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = "Discard unsaved changes?"
        alert.informativeText = "Settings goes back to the last save. This cannot be undone."
        alert.addButton(withTitle: "Discard").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            self?.discard()
        }
    }

    /// Back to the last save; when the file changed on disk meanwhile, to the file.
    private func discard() {
        stopRecording()
        if let disk = diskConfig {
            load(
                global: disk.snapshot.global, items: disk.snapshot.items,
                globalCommands: disk.snapshot.globalCommands, problems: disk.problems)
            return
        }
        model.discard()
        reloadSections()
        updateFoot()
    }

    @objc private func reloadFromDisk() {
        guard let disk = diskConfig else { return }
        load(
            global: disk.snapshot.global, items: disk.snapshot.items, globalCommands: disk.snapshot.globalCommands,
            problems: disk.problems)
    }

    /// Keeps the window's values; the file's content becomes what they are compared with and what Discard returns to.
    @objc private func keepMine() {
        guard let disk = diskConfig else { return }
        model.rebase(disk.snapshot, problems: disk.problems)
        diskConfig = nil
        updateFoot()
    }

    /// What the sidebar says when a save failed; empty while saves work.
    static func saveStatusText(_ error: String?) -> String {
        guard let error = error else { return "" }
        let reason = error.hasSuffix(".") ? error : error + "."  // POSIX texts have no final period
        return "Not saved: \(reason) The changes stay in this window until a save works."
    }

    /// Shows the outcome of the last save under the sidebar; an error stays until a save works.
    func saveFailed(_ error: String?) {
        guard isViewLoaded else { return }
        saveStatus.stringValue = SettingsController.saveStatusText(error)
        layoutFoot()
    }

    // MARK: - Sidebar foot
    private static let footButtonsY: CGFloat = 84

    private func buildFoot(in root: NSView) {
        let width = (SettingsController.sidebarWidth - 32) / 2
        let y = root.frame.height - SettingsController.footButtonsY
        discardButton = SettingsUI.button("Discard", target: self, action: #selector(discardClicked))
        discardButton.frame = NSRect(x: 12, y: y, width: width, height: 28)
        root.addSubview(discardButton)
        saveButton = SettingsUI.button("Save", target: self, action: #selector(saveClicked))
        saveButton.frame = NSRect(x: 20 + width, y: y, width: width, height: 28)
        saveButton.keyEquivalent = "s"
        saveButton.keyEquivalentModifierMask = .command
        root.addSubview(saveButton)

        let text = SettingsUI.wrapping("Config changed on disk.", size: 12, color: .labelColor)
        text.tag = 1
        diskBar.addSubview(text)
        let reload = SettingsUI.button("Reload", target: self, action: #selector(reloadFromDisk))
        reload.controlSize = .small
        reload.tag = 2
        reload.toolTip = "Load the file and drop the unsaved changes"
        diskBar.addSubview(reload)
        let keep = SettingsUI.button("Keep mine", target: self, action: #selector(keepMine))
        keep.controlSize = .small
        keep.tag = 3
        keep.toolTip = "Keep the changes in this window; Save writes them over the file"
        diskBar.addSubview(keep)
        diskBar.setAccessibilityLabel("Config changed on disk")
        root.addSubview(diskBar)
        updateFoot()
    }

    /// Save and Discard follow the draft; the disk bar shows while a changed file waits.
    private func updateFoot() {
        guard isViewLoaded, saveButton != nil else { return }
        let dirty = model.isDirty
        saveButton.isEnabled = dirty
        discardButton.isEnabled = dirty
        diskBar.isHidden = diskConfig == nil
        layoutFoot()
    }

    /// Stacks, upward from the Save row: the save error, then the disk bar.
    private func layoutFoot() {
        let width = SettingsController.sidebarWidth - 24
        var bottom = view.frame.height - SettingsController.footButtonsY - 8
        if !saveStatus.stringValue.isEmpty {
            let h = SettingsUI.height(of: saveStatus, width: width - 8)
            saveStatus.frame = NSRect(x: 16, y: bottom - h, width: width - 8, height: h)
            bottom -= h + 8
        } else {
            saveStatus.frame = .zero
        }
        if !diskBar.isHidden, let text = diskBar.viewWithTag(1) as? NSTextField {
            let textHeight = SettingsUI.height(of: text, width: width - 20)
            let h = textHeight + 50
            diskBar.frame = NSRect(x: 12, y: bottom - h, width: width, height: h)
            text.frame = NSRect(x: 10, y: 8, width: width - 20, height: textHeight)
            let half = (width - 26) / 2
            diskBar.viewWithTag(2)?.frame = NSRect(x: 10, y: textHeight + 16, width: half, height: 24)
            diskBar.viewWithTag(3)?.frame = NSRect(x: 16 + half, y: textHeight + 16, width: half, height: 24)
        }
    }

    // MARK: - Closing
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.makeFirstResponder(nil)  // a field being edited commits first
        guard model.isDirty else { return true }
        askToSave(in: sender) { [weak sender] closeNow in if closeNow { sender?.close() } }
        return false
    }

    /// Asks Save / Discard / Cancel for unsaved changes; `done(true)` when the window may go (saved or discarded).
    func askToSave(in window: NSWindow, done: @escaping (Bool) -> Void) {
        let alert = NSAlert()
        alert.messageText = "Save changes to Settings?"
        alert.informativeText = "Your changes are lost if you don't save them."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Discard").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self = self else { return }
            switch response {
            case .alertFirstButtonReturn: done(self.save())
            case .alertSecondButtonReturn:
                self.model.discard()
                done(true)
            default: done(false)
            }
        }
    }

    // MARK: - Recording
    private func allHotkeyFields() -> [HotkeyField] {
        guard isViewLoaded else { return [] }
        var fields: [HotkeyField] = []
        func walk(_ v: NSView) {
            if let f = v as? HotkeyField { fields.append(f) }
            v.subviews.forEach(walk)
        }
        walk(view)
        return fields
    }

    /// Ends any running recording (the window closes or loses focus).
    func stopRecording() { allHotkeyFields().forEach { $0.cancelRecording() } }

    @objc private func revealConfig() {
        let url = AppPaths.config
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([url.deletingLastPathComponent()])
        }
    }

    // MARK: - Sidebar
    func numberOfRows(in tableView: NSTableView) -> Int { Section.allCases.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = NSTableCellView()
        let icon = NSImageView(frame: NSRect(x: 6, y: 5, width: 18, height: 18))
        icon.image = NSImage(systemSymbolName: SettingsController.sectionSymbols[row], accessibilityDescription: nil)
        icon.contentTintColor = .controlAccentColor
        cell.addSubview(icon)
        let title = SettingsUI.label(SettingsController.sectionTitles[row], size: 13)
        title.frame = NSRect(x: 30, y: 5, width: 120, height: 18)
        cell.addSubview(title)
        cell.textField = title
        var count: Int?
        if row == Section.hud.rawValue { count = model.items.count }
        if row == Section.global.rawValue { count = model.globalCommands.count }
        if let count = count {
            let badge = SettingsUI.label("\(count)", size: 11, color: .secondaryLabelColor)
            badge.alignment = .right
            badge.frame = NSRect(x: SettingsController.sidebarWidth - 70, y: 6, width: 40, height: 16)
            cell.addSubview(badge)
        }
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard let section = Section(rawValue: sidebar.selectedRow) else { return }
        stopRecording()
        view.window?.makeFirstResponder(nil)
        showSection(section)
    }
}
