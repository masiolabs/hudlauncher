import Cocoa
import UniformTypeIdentifiers

// MARK: - Action editor
/// The part of a command form that makes the command, one pane per action type (the type is fixed when the command
/// is added, so there is no type switch): the app, the window command, the keys to press, the shell command.
/// Same for HUD commands and global keys.
final class ActionEditor: FlippedView, NSComboBoxDataSource, NSComboBoxDelegate, NSTextViewDelegate {
    /// The entry being edited, and how to write it back (`immediate` false while typing).
    var entry: () -> HUDCommand? = { nil }
    var update: (_ entry: HUDCommand, _ immediate: Bool) -> Void = { _, _ in }
    weak var recorder: KeyInterceptor? { didSet { keysField.recorder = recorder } }
    /// "Move to Shell" was clicked: the entry is now a shell command (already written through `update`).
    var onMovedToShell: (() -> Void)?
    /// The shown pane changed its height (a hint appeared or went): the form moves what is under it.
    var onLayoutChange: (() -> Void)?
    /// The height the shown pane needs; the form puts the name and key fields under it.
    private(set) var contentHeight: CGFloat = 0
    private let appPane = FlippedView()
    private let keysPane = FlippedView()
    private let shellPane = FlippedView()
    private let windowPane = FlippedView()
    /// An entry of a type this version does not know: read only, it says so and keeps the entry as it is.
    private let unknownPane = FlippedView()
    private let unknownText = SettingsUI.wrapping("", size: 12, color: .labelColor)
    private var windowButtons: [WindowCommand: NSButton] = [:]
    private let windowText = SettingsUI.wrapping("")

    // Open app
    private let appBox = NSComboBox()
    private let chooseButton = SettingsUI.button("Choose…", target: nil, action: nil)
    private let appIconView = NSImageView()
    private let appPathLabel = SettingsUI.label("", size: 11, color: .secondaryLabelColor)
    private let appHint = SettingsUI.wrapping("")
    /// A command-line program in Open app: a neutral box saying so, with the one move to another type.
    private let cliBox = SettingsUI.box()
    private let cliText = SettingsUI.wrapping(
        "This is a command-line program, not an app: Open app cannot run it; a shell command can.", size: 11,
        color: .labelColor)
    private let moveToShellButton = SettingsUI.button("Move to Shell", target: nil, action: nil)
    private var catalogCache: [AppEntry] = []
    private var matches: [AppEntry] = []

    // Press keys
    private var keysField: HotkeyField!
    private let specialButton = NSPopUpButton(frame: .zero, pullsDown: true)
    static let specialKeys: [(title: String, value: String)?] = [
        ("Esc", "esc"), ("⌘ Tab", "cmd+tab"), ("⌘ Space", "cmd+space"), nil,
        ("Volume Up", "volumeup"), ("Volume Down", "volumedown"), ("Mute", "mute"), nil,
        ("Play / Pause", "playpause"), ("Next Track", "nexttrack"), ("Previous Track", "prevtrack"), nil,
        ("Brightness Up", "brightnessup"), ("Brightness Down", "brightnessdown"),
    ]

    // Run shell
    private let commandScroll = NSScrollView()
    private let commandView = NSTextView()
    private let runNowButton = SettingsUI.button("Run now", target: nil, action: nil)
    private let resultBox = SettingsUI.box()
    private let resultTitle = SettingsUI.caption("Last run")
    private let resultLine = SettingsUI.label("", size: 11, weight: .semibold)
    private let resultText = SettingsUI.wrapping("", size: 11)
    private var shellObserver: NSObjectProtocol?

    let width: CGFloat

    init(width: CGFloat) {
        self.width = width
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 260))
        for pane in [appPane, keysPane, shellPane, windowPane, unknownPane] {
            pane.frame = NSRect(x: 0, y: 0, width: width, height: 260)
            addSubview(pane)
        }
        buildAppPane(); buildKeysPane(); buildShellPane(); buildWindowPane(); buildUnknownPane()
        shellObserver = NotificationCenter.default.addObserver(
            forName: ShellRunner.didFinish, object: nil, queue: .main
        ) { [weak self] note in
            guard let self = self, let command = note.object as? String, command == self.entry()?.value else { return }
            self.showLastResult()
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit { if let o = shellObserver { NotificationCenter.default.removeObserver(o) } }

    // MARK: - Layout of the panes
    private func buildAppPane() {
        let caption = SettingsUI.caption("App"); caption.frame = NSRect(x: 0, y: 0, width: width, height: 14)
        appBox.frame = NSRect(x: 0, y: 18, width: width - 100, height: 26)
        appBox.usesDataSource = true; appBox.dataSource = self; appBox.delegate = self
        appBox.completes = true; appBox.numberOfVisibleItems = 8
        appBox.placeholderString = "Type an app name"
        appBox.setAccessibilityLabel("App")
        chooseButton.frame = NSRect(x: width - 92, y: 17, width: 92, height: 28)
        chooseButton.target = self; chooseButton.action = #selector(chooseApp)
        appIconView.frame = NSRect(x: 0, y: 54, width: 20, height: 20)
        appPathLabel.frame = NSRect(x: 26, y: 56, width: width - 26, height: 16)
        appHint.frame = NSRect(x: 0, y: 80, width: width, height: 30)
        let cliTextHeight = SettingsUI.height(of: cliText, width: width - 20)
        cliBox.frame = NSRect(x: 0, y: 80, width: width, height: cliTextHeight + 50)
        cliText.frame = NSRect(x: 10, y: 8, width: width - 20, height: cliTextHeight)
        moveToShellButton.sizeToFit()
        moveToShellButton.frame.origin = NSPoint(x: 6, y: cliTextHeight + 14)
        moveToShellButton.target = self; moveToShellButton.action = #selector(moveToShell)
        [cliText, moveToShellButton].forEach(cliBox.addSubview)
        cliBox.isHidden = true
        [caption, appBox, chooseButton, appIconView, appPathLabel, appHint, cliBox].forEach(appPane.addSubview)
    }

    private func buildUnknownPane() {
        let caption = SettingsUI.caption("Action"); caption.frame = NSRect(x: 0, y: 0, width: width, height: 14)
        unknownText.frame = NSRect(x: 0, y: 18, width: width, height: 30)
        [caption, unknownText].forEach(unknownPane.addSubview)
    }

    private func buildKeysPane() {
        let caption = SettingsUI.caption("Keys it presses");
        caption.frame = NSRect(x: 0, y: 0, width: width, height: 14)
        keysField = HotkeyField(
            frame: NSRect(x: 0, y: 18, width: width, height: HotkeyField.height),
            accessibilityName: "Keys to press", wide: true)
        keysField.refusalRules = { BindingRules.pressKeysRefusal }
        keysField.onChange = { [weak self] value in
            guard let self = self, var e = self.entry() else { return }
            e.value = value
            self.update(e, true)
        }
        // Under the field's warning line: keys that cannot be pressed while recording.
        specialButton.frame = NSRect(x: 0, y: 18 + HotkeyField.height - 4, width: 130, height: 28)
        specialButton.addItem(withTitle: "Special")
        for key in ActionEditor.specialKeys {
            if let key = key {
                specialButton.addItem(withTitle: key.title)
                specialButton.lastItem?.representedObject = key.value
            } else {
                specialButton.menu?.addItem(.separator())
            }
        }
        specialButton.target = self; specialButton.action = #selector(pickSpecial)
        specialButton.setAccessibilityLabel("Special keys")
        let hint = SettingsUI.wrapping(
            "Record the combination by pressing it. Everything is allowed here, even a single letter: this is what gets pressed, not what is listened for. Keys you cannot press while recording (Esc, ⌘Tab, ⌘Space, media keys) come from Special.\nThe keys go to the app that was in front before the HUD opened."
        )
        hint.frame = NSRect(
            x: 0, y: specialButton.frame.maxY + 8, width: width, height: SettingsUI.height(of: hint, width: width))
        keysPane.frame.size.height = hint.frame.maxY
        [caption, keysField, specialButton, hint].forEach(keysPane.addSubview)
    }

    private func buildShellPane() {
        let caption = SettingsUI.caption("Command"); caption.frame = NSRect(x: 0, y: 0, width: width, height: 14)
        commandScroll.frame = NSRect(x: 0, y: 18, width: width, height: 64)
        commandScroll.hasVerticalScroller = true; commandScroll.borderType = .bezelBorder
        commandView.frame = NSRect(x: 0, y: 0, width: width - 4, height: 64)
        commandView.isRichText = false; commandView.allowsUndo = true
        commandView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        commandView.isAutomaticQuoteSubstitutionEnabled = false
        commandView.isAutomaticDashSubstitutionEnabled = false
        commandView.isAutomaticTextReplacementEnabled = false
        commandView.isAutomaticSpellingCorrectionEnabled = false
        commandView.autoresizingMask = [.width]
        commandView.textContainer?.widthTracksTextView = true
        commandView.delegate = self
        commandView.setAccessibilityLabel("Command")
        commandScroll.documentView = commandView
        runNowButton.frame = NSRect(x: 0, y: 88, width: 96, height: 28)
        runNowButton.target = self; runNowButton.action = #selector(runNow)
        let runHint = SettingsUI.label(
            "Runs in your login shell, like Terminal.", size: 11, color: .secondaryLabelColor)
        runHint.frame = NSRect(x: 104, y: 94, width: width - 104, height: 16)
        resultBox.frame = NSRect(x: 0, y: 124, width: width, height: 80)
        resultTitle.frame = NSRect(x: 10, y: 8, width: width - 20, height: 14)
        resultLine.frame = NSRect(x: 10, y: 24, width: width - 20, height: 16)
        resultText.frame = NSRect(x: 10, y: 42, width: width - 20, height: 34)
        resultText.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        resultText.setAccessibilityLabel("Last run")
        [resultTitle, resultLine, resultText].forEach(resultBox.addSubview)
        shellPane.frame.size.height = resultBox.frame.maxY
        [caption, commandScroll, runNowButton, runHint, resultBox].forEach(shellPane.addSubview)
    }

    /// All window commands as buttons with their picture and title, in three groups; one is selected.
    private func buildWindowPane() {
        let gap: CGFloat = 6
        let buttonHeight: CGFloat = 26
        var y: CGFloat = 0
        let captions = [
            "What the window does", "Move focus to the window on the", "Send the window to the display on the",
        ]
        for (g, group) in WindowCommand.pickerGroups.enumerated() {
            let caption =
                g == 0
                ? SettingsUI.caption(captions[g]) : SettingsUI.label(captions[g], size: 11, color: .secondaryLabelColor)
            caption.frame = NSRect(x: 0, y: y, width: width, height: 14)
            windowPane.addSubview(caption)
            y += 18
            let perRow = g == 0 ? 3 : 4
            let w = floor((width - gap * CGFloat(perRow - 1)) / CGFloat(perRow))
            for (i, command) in group.enumerated() {
                let title =
                    g == 0
                    ? command.title
                    : (command.focusDirection ?? command.displayDirection).map { "\($0)".capitalized } ?? command.title
                let b = NSButton(
                    title: " " + title, image: WindowGlyphView.image(command, size: NSSize(width: 16, height: 12)),
                    target: self,
                    action: #selector(pickWindowCommand(_:)))
                b.bezelStyle = .rounded
                b.setButtonType(.pushOnPushOff)
                b.imagePosition = .imageLeading
                b.imageHugsTitle = true
                b.font = .systemFont(ofSize: 12)
                b.setAccessibilityLabel(command.title)
                let col = i % perRow, row = i / perRow
                b.frame = NSRect(
                    x: CGFloat(col) * (w + gap), y: y + CGFloat(row) * (buttonHeight + 4), width: w,
                    height: buttonHeight)
                windowButtons[command] = b
                windowPane.addSubview(b)
            }
            y += CGFloat((group.count + perRow - 1) / perRow) * (buttonHeight + 4) + 8
        }
        // The text under the pictures: as tall as the longest of the groups' texts, so nothing below moves.
        let textHeight =
            WindowCommand.allCases.map { command -> CGFloat in
                windowText.stringValue = command.pickerText
                return SettingsUI.height(of: windowText, width: width)
            }.max() ?? 30
        windowText.frame = NSRect(x: 0, y: y, width: width, height: textHeight)
        windowPane.addSubview(windowText)
        windowPane.frame.size.height = y + textHeight
    }

    // MARK: - Showing an entry
    /// Fills the editor from the current entry. Call when the selection changes or the entry changed elsewhere.
    func reload() {
        guard let e = entry() else { return }
        let type = e.actionType
        appPane.isHidden = type != .app
        keysPane.isHidden = type != .keys
        shellPane.isHidden = type != .shell
        windowPane.isHidden = type != .window
        unknownPane.isHidden = type != nil
        switch type {
        case .window?:
            showWindowCommand(WindowCommand(rawValue: e.value))
            contentHeight = windowPane.frame.height
        case .keys?:
            keysField.setValue(e.value)
            contentHeight = keysPane.frame.height
        case .shell?:
            if commandView.string != e.value { commandView.string = e.value }
            showLastResult()
            contentHeight = shellPane.frame.height
        case .app?:
            if appBox.stringValue != e.value { appBox.stringValue = e.value }
            showAppState(e)
        case nil:
            unknownText.stringValue = ActionEditor.unknownTypeText(e.type)
            unknownText.frame.size.height = SettingsUI.height(of: unknownText, width: width)
            unknownPane.frame.size.height = unknownText.frame.maxY
            contentHeight = unknownPane.frame.height
        }
        frame.size.height = contentHeight
    }

    /// What the form says about an entry of an unknown type.
    static func unknownTypeText(_ type: String) -> String {
        "Its type «\(type)» is not known to this version of HUD Launcher, so its key does nothing. Settings shows "
            + "it read only and keeps it in the config file as it is; edit it there, or delete it here."
    }

    private func showWindowCommand(_ command: WindowCommand?) {
        for (c, b) in windowButtons {
            let on = c == command
            b.state = on ? .on : .off
            b.bezelColor = on ? .controlAccentColor : nil
        }
        windowText.stringValue = command?.pickerText ?? ""
    }

    func stopRecording() { keysField.cancelRecording() }

    /// Puts the cursor where a new command starts: the app name, or the shell command.
    func focusFirstField() {
        switch entry()?.actionType {
        case .app?: window?.makeFirstResponder(appBox)
        case .shell?: window?.makeFirstResponder(commandView)
        default: break
        }
    }

    @objc private func pickWindowCommand(_ sender: NSButton) {
        guard var e = entry(), let command = windowButtons.first(where: { $0.value === sender })?.key else { return }
        let value = command.rawValue
        showWindowCommand(command)
        let old = WindowCommand(rawValue: e.value)?.title
        e.value = value
        // Keep the HUD name in step while it is still a placeholder or the previous command's title.
        let label = e.label.trimmingCharacters(in: .whitespaces)
        if let title = WindowCommand(rawValue: value)?.title,
            CommandList.isPlaceholderName(label) || label == old
        {
            e.label = title
        }
        update(e, true)
    }

    // MARK: - Open app
    private func showAppState(_ e: HUDCommand) {
        // Older configs (and hand-written ones) may carry no icon path: resolve the name like the launcher does.
        let resolved =
            e.iconPath ?? (AppCatalog.classify(e.value) == .name ? AppCatalog.appURL(for: e.value)?.path : nil)
        appIconView.image = SettingsUI.appIcon(path: resolved)
        appPathLabel.stringValue = resolved ?? ""
        cliBox.isHidden = true
        appHint.isHidden = false
        appHint.textColor = .secondaryLabelColor
        let value = e.value.trimmingCharacters(in: .whitespaces)
        switch AppCatalog.classify(value) {
        case .notAnApp:
            appHint.isHidden = true
            cliBox.isHidden = false
        case .missing:
            appHint.stringValue = "Nothing is at this path."
            appHint.textColor = .systemRed
        case .app:
            appHint.stringValue = ""
        case .name:
            if value.isEmpty {
                appHint.stringValue =
                    "Type a name and pick from installed apps, or Choose… to browse. The name in the HUD and the icon fill in by themselves."
            } else if resolved == nil {
                appHint.stringValue = "No installed app with this name was found; it will be opened with `open -a`."
                appHint.textColor = .secondaryLabelColor
            } else {
                appHint.stringValue = ""
            }
        }
        // With no path line to show, the box and the hint move up into its place.
        let below: CGFloat = resolved == nil ? 54 : 80
        cliBox.frame.origin.y = below
        appHint.frame.origin.y = below
        // The pane ends under what it shows: the box, the hint, or the path line.
        let bottom: CGFloat
        if !cliBox.isHidden {
            bottom = cliBox.frame.maxY
        } else if !appHint.stringValue.isEmpty {
            appHint.frame.size.height = SettingsUI.height(of: appHint, width: width)
            bottom = appHint.frame.maxY
        } else {
            bottom = appPathLabel.frame.maxY
        }
        if contentHeight != bottom || frame.height != bottom {
            contentHeight = bottom
            frame.size.height = bottom
            onLayoutChange?()
        }
    }

    /// Writes the app the user typed or picked: name, icon path, and the HUD name if it was still the default.
    private func commitApp(_ text: String) {
        guard var e = entry() else { return }
        let value = text.trimmingCharacters(in: .whitespaces)
        let oldValue = e.value
        var name = value
        var path: String?
        if AppCatalog.classify(value) == .app {
            let expanded = NSString(string: value).expandingTildeInPath
            path = expanded
            name = URL(fileURLWithPath: expanded).deletingPathExtension().lastPathComponent
        } else if let hit = catalog().first(where: { $0.name.caseInsensitiveCompare(value) == .orderedSame }) {
            name = hit.name; path = hit.path
        } else if AppCatalog.classify(value) == .name, !value.isEmpty {
            path = AppCatalog.appURL(for: value)?.path
        }
        e.value = name
        e.iconPath = path
        let label = e.label.trimmingCharacters(in: .whitespaces)
        if CommandList.isPlaceholderName(label) || label == oldValue { e.label = name }
        appBox.stringValue = name
        update(e, true)
        showAppState(e)
    }

    private func catalog() -> [AppEntry] {
        if catalogCache.isEmpty { catalogCache = AppCatalog.installedApps() }
        return catalogCache
    }

    @objc private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard let window = window else { return }
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.commitApp(url.path)
        }
    }

    /// The one move between types: a command-line program in Open app becomes a shell command, name and key kept.
    @objc private func moveToShell() {
        guard var e = entry() else { return }
        e.type = ActionType.shell.rawValue
        e.iconPath = nil
        update(e, true)
        onMovedToShell?()
    }

    func numberOfItems(in comboBox: NSComboBox) -> Int { matches.count }
    func comboBox(_ comboBox: NSComboBox, objectValueForItemAt index: Int) -> Any? {
        matches.indices.contains(index) ? matches[index].name : nil
    }
    func comboBox(_ comboBox: NSComboBox, completedString string: String) -> String? {
        AppCatalog.matches(string, in: catalog(), limit: 1).first {
            $0.name.lowercased().hasPrefix(string.lowercased())
        }?.name
    }
    func comboBox(_ comboBox: NSComboBox, indexOfItemWithStringValue string: String) -> Int {
        matches.firstIndex { $0.name == string } ?? NSNotFound
    }

    func controlTextDidChange(_ obj: Notification) {
        guard (obj.object as? NSComboBox) === appBox else { return }
        matches = AppCatalog.matches(appBox.stringValue, in: catalog())
        appBox.reloadData()
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        guard (obj.object as? NSComboBox) === appBox else { return }
        if appBox.stringValue != entry()?.value { commitApp(appBox.stringValue) }
    }

    func comboBoxWillPopUp(_ notification: Notification) {
        matches = AppCatalog.matches(appBox.stringValue, in: catalog())
        if matches.isEmpty { matches = Array(catalog().prefix(40)) }
        appBox.reloadData()
    }

    func comboBoxSelectionDidChange(_ notification: Notification) {
        let i = appBox.indexOfSelectedItem
        guard matches.indices.contains(i) else { return }
        commitApp(matches[i].name)
    }

    // MARK: - Press keys
    @objc private func pickSpecial() {
        guard let value = specialButton.selectedItem?.representedObject as? String, var e = entry() else { return }
        e.value = value
        update(e, true)
        keysField.setValue(value)
    }

    // MARK: - Run shell
    func textDidChange(_ notification: Notification) {
        guard var e = entry() else { return }
        e.value = commandView.string
        update(e, false)
        showLastResult()
    }

    @objc private func runNow() {
        guard let e = entry() else { return }
        let command = e.value
        guard !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        resultLine.stringValue = "Running…"
        resultLine.textColor = .secondaryLabelColor
        resultText.stringValue = ""
        ShellRunner.shared.run(command)
    }

    private func showLastResult() {
        guard let e = entry(), let r = ShellRunner.shared.lastResult(for: e.value) else {
            resultLine.stringValue = "Not run yet in this session."
            resultLine.textColor = .secondaryLabelColor
            resultText.stringValue = ""
            return
        }
        let time = DateFormatter.localizedString(from: r.started, dateStyle: .none, timeStyle: .short)
        resultLine.stringValue = String(format: "exit %d · %@ · %.1f s", r.exitCode, time, r.duration)
        resultLine.textColor = r.exitCode == 0 ? .systemGreen : .systemRed
        let err = r.stderrTail.trimmingCharacters(in: .whitespacesAndNewlines)
        let out = r.stdoutTail.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = !err.isEmpty ? err : (out.isEmpty ? "(no output)" : out)
        // The box shows the end, where the error usually is.
        resultText.stringValue = String(
            text.split(separator: "\n", omittingEmptySubsequences: false).suffix(2).joined(separator: "\n"))
        resultText.textColor = err.isEmpty ? .secondaryLabelColor : .systemRed
        resultText.toolTip = text
    }
}
