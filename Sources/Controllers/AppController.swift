import Cocoa

// MARK: - App controller
/// Owns the config (read, save, push to the event tap), the Settings window and what a matched binding does:
/// open or close the HUD, run a HUD command or a global key, give focus back to the app that was in front. Also the
/// Welcome and About windows.
final class AppController {
    let hud = HUDController()
    weak var interceptor: KeyInterceptor?
    private var settingsWindow: NSWindow?
    private weak var settings: SettingsController?
    private var welcomeWindow: NSWindow?
    private weak var welcome: WelcomeController?
    private var aboutWindow: NSWindow?
    /// willClose observers of the Welcome and About windows, by window.
    private var closeObservers: [ObjectIdentifier: NSObjectProtocol] = [:]
    private(set) var global = GlobalConfig()
    private(set) var items: [HUDCommand] = []
    private(set) var globalCommands: [GlobalKey] = []
    /// The app in front when the HUD opened: HUD commands target it and it gets focus back when the HUD closes.
    private var lastFrontApp: NSRunningApplication?

    /// Reads and writes the config file (per-entry tolerant reading, backup before overwriting a file with problems).
    private let store = ConfigStore()
    private var settingsCloseObserver: NSObjectProtocol?
    private var settingsResignObserver: NSObjectProtocol?
    /// Watches the config file while Settings is open (a dotfile pulled from another Mac, an outside edit).
    private var settingsPollTimer: Timer?
    /// How often the config file is checked for outside changes while Settings is open.
    private static let settingsPollInterval: TimeInterval = 1
    /// How long a Press keys HUD command waits for the restored app to become key before posting.
    private static let keystrokeFocusDelay: TimeInterval = 0.08

    init() {
        hud.onAction = { [weak self] item in self?.runHUDCommand(item) }
        hud.onClose = { [weak self] in self?.closeHUD() }
        hud.onFallbackKey = { [weak self] hotkey in self?.interceptor?.handleFallbackKey(hotkey) }
        loadConfig()
    }

    // MARK: - Config
    /// Re-reads the config (AppPaths.config) if it changed on disk and pushes it to the interceptor.
    func loadConfig(force: Bool = false) {
        guard store.load(force: force) else { pushConfig(); return }
        let root = store.root
        self.global = root.global
        self.items = root.items
        self.globalCommands = root.globalCommands ?? []
        for problem in store.problems { Log.warning("Config: \(problem)") }
        Log.info(
            "Config loaded: \(items.count) HUD items, \(globalCommands.count) global commands, triggers \(global.triggers.joined(separator: ", "))"
        )
        pushConfig()
        welcome?.refresh()
        // Any read (a HUD open too) takes the file's new stamp, so Settings' own poll would miss this change:
        // Settings gets every read (it loads it, or offers it beside its unsaved changes).
        settingsRead()
    }

    /// Hands what was read last to an open Settings.
    private func settingsRead() {
        settings?.configRead(
            SettingsModel.Snapshot(global: global, items: items, globalCommands: globalCommands),
            problems: store.problems)
    }

    func pushConfig() {
        interceptor?.updateConfig(global: global, items: items, globalCommands: globalCommands)
    }

    /// Writes the config and pushes it to the interceptor; returns why the write failed.
    @discardableResult
    func saveConfig() -> String? {
        var failure: String?
        do {
            try store.save(ConfigRoot(global: global, items: items, globalCommands: globalCommands))
            Log.info("Config saved")
        } catch {
            Log.error("Failed to save the config: \(error.localizedDescription)")
            failure = error.localizedDescription
        }
        pushConfig()
        return failure
    }

    // MARK: - Bindings (main thread)
    /// What a matched binding does.
    func run(_ action: BindingAction) {
        switch action {
        case .showHUD:
            lastFrontApp = NSWorkspace.shared.frontmostApplication
            Log.info("HUD opened")
            Log.debug("HUD opened over \(lastFrontApp?.localizedName ?? "no app")")
            showHUD()
            welcome?.hudOpened()
        case .closeHUD:
            closeHUD()
        case .runHUDCommand(let item):
            Log.debug("HUD command matched: \(item.key)")
            runHUDCommand(item)
        case .runGlobalKey(let item):
            Log.debug("Global key matched: \(item.label)")
            ActionRunner.perform(item)
        }
    }

    // MARK: - HUD
    func showHUD() {
        loadConfig()
        interceptor?.setHUDOpen(true)
        hud.show(items: items, theme: global.theme)
    }

    private func hideHUD() {
        Log.debug("Hiding the HUD")
        interceptor?.setHUDOpen(false)
        hud.hide()
    }

    /// Closes the HUD and gives focus back to the app that was in front when it opened.
    func closeHUD() {
        interceptor?.setHUDOpen(false)
        hideHUD()
        if let app = lastFrontApp {
            Log.debug("Giving focus back to \(app.localizedName ?? "the previous app")")
            app.activate()
        }
    }

    func runHUDCommand(_ item: HUDCommand) {
        Log.debug("Running HUD command \(item.label)")
        closeHUD()
        switch AppController.hudRun(for: item) {
        case .afterFocusDelay:
            // Give the restored app a moment to become key before posting keystrokes to it.
            DispatchQueue.main.asyncAfter(deadline: .now() + AppController.keystrokeFocusDelay) {
                ActionRunner.perform(item)
            }
        case .atOnceOnPreviousApp:
            ActionRunner.perform(item, target: lastFrontApp)
        }
    }

    /// How a HUD item runs once the HUD is closed: Press keys a moment later, in the app then in front (the restored
    /// one); anything else at once, with the app that was in front before the HUD opened as its target.
    enum HUDRun: Equatable { case afterFocusDelay, atOnceOnPreviousApp }

    static func hudRun(for item: HUDCommand) -> HUDRun {
        item.actionType == .keys ? .afterFocusDelay : .atOnceOnPreviousApp
    }

    // MARK: - First run
    /// The first launch: writes a config holding the starter set, so the HUD is not empty and Welcome's checkboxes
    /// start checked.
    func writeStarterConfig() {
        loadConfig(force: true)
        items = StarterSet.items
        Log.info("First launch: config written with the starter set (\(items.count) HUD commands)")
        saveConfig()
    }

    /// Adds or removes one starter entry (a Welcome checkbox).
    func setStarter(_ entry: HUDCommand, on: Bool) {
        loadConfig()
        items = StarterSet.setting(entry, on: on, in: items)
        saveConfig()
        settingsRead()  // unsaved changes in Settings stay, with the file's new content offered beside them
    }

    /// A launch without permission (not the first one): the system Accessibility prompt alone, whose own button
    /// opens the settings pane. Not the pane as well - one press, one window.
    func requestAccessibility() {
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// Welcome's and General's Open System Settings: the Accessibility pane alone, no system prompt. The app is
    /// already in the pane's list, switched off: asking AXIsProcessTrusted() at launch put it there (tried on
    /// macOS 15, 2026-12-10).
    func openAccessibilitySettings() {
        if let url = AppPaths.accessibilitySettings { NSWorkspace.shared.open(url) }
    }

    // MARK: - Welcome and About
    func showWelcome() {
        Log.info("Welcome opened")
        loadConfig()
        becomeRegular()
        if welcomeWindow == nil {
            let ctrl = WelcomeController()
            ctrl.trigger = global.triggers.first { Hotkey($0) != nil } ?? "opt+s"
            ctrl.theme = global.theme
            ctrl.donationTitle = AppLinks.donationTitle()
            ctrl.isInConfig = { [weak self] entry in StarterSet.contains(entry, in: self?.items ?? []) }
            ctrl.isKeyTaken = { [weak self] entry in
                (self?.items ?? []).contains { Hotkey($0.key) != nil && Hotkey($0.key) == Hotkey(entry.key) }
            }
            ctrl.onToggle = { [weak self] entry, on in self?.setStarter(entry, on: on) }
            ctrl.onRequestPermission = { [weak self] in self?.openAccessibilitySettings() }
            ctrl.onOpenHelp = { [weak self] in self?.showSettings(section: .help) }
            ctrl.onOpenDonation = { if let url = AppLinks.donation { NSWorkspace.shared.open(url) } }
            let win = NSWindow(contentViewController: ctrl)
            win.styleMask = [.titled, .closable]
            win.title = "Welcome to HUD Launcher"
            win.isReleasedWhenClosed = false
            placeOnActiveDisplay(win)
            welcomeWindow = win
            welcome = ctrl
            onClose(win) { [weak self] in
                Log.info("Welcome closed")
                self?.welcomeWindow = nil
            }
        } else {
            welcome?.refresh()
        }
        present(welcomeWindow)
    }

    func showAbout() {
        becomeRegular()
        if aboutWindow == nil {
            let ctrl = AboutController()
            ctrl.onOpenHelp = { [weak self] in self?.showSettings(section: .help) }
            let win = NSWindow(contentViewController: ctrl)
            win.styleMask = [.titled, .closable]
            win.title = "About HUD Launcher"
            win.isReleasedWhenClosed = false
            placeOnActiveDisplay(win)
            aboutWindow = win
            onClose(win) { [weak self] in self?.aboutWindow = nil }
        }
        present(aboutWindow)
    }

    /// Runs `action` once when `window` closes, then puts the app back in the menu bar only if no window is left.
    private func onClose(_ window: NSWindow, _ action: @escaping () -> Void) {
        let id = ObjectIdentifier(window)
        closeObservers[id] = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self, weak window] _ in
            action()
            if let observer = self?.closeObservers.removeValue(forKey: id) {
                NotificationCenter.default.removeObserver(observer)
            }
            self?.updateActivationPolicy(closing: window)
        }
    }

    /// The app shows in the Dock and ⌘Tab while one of its windows (Settings, Welcome, About) is open.
    private func updateActivationPolicy(closing: NSWindow? = nil) {
        let open = [settingsWindow, welcomeWindow, aboutWindow].contains { $0 != nil && $0 !== closing }
        NSApp.setActivationPolicy(open ? .regular : .accessory)
    }

    /// A tray click: brings forward our open window when none of them can be seen where the user is (TrayClick).
    /// Returns false when the tray menu should show instead.
    func bringHiddenWindowForward() -> Bool {
        let order = NSApp.orderedWindows
        let open = [settingsWindow, welcomeWindow, aboutWindow].compactMap { $0 }
            .sorted { (order.firstIndex(of: $0) ?? .max) < (order.firstIndex(of: $1) ?? .max) }
        let decision = TrayClick.decide(
            open.map { TrayClick.Window(onActiveSpace: $0.isOnActiveSpace, minimized: $0.isMiniaturized) })
        guard case .bringForward(let index) = decision else { return false }
        Log.info("Tray click: bringing \(open[index].title) forward from another Space")
        present(open[index])
        return true
    }

    /// Every window of ours (Settings, Welcome, About) is created only after the app turns regular. A window created
    /// while the app is still an accessory sticks to another app's full-screen Space, where a regular app's windows and
    /// tray menu cannot show; created after the switch, it opens on a desktop and macOS switches there - the standard
    /// behaviour of menu-bar apps that show their settings in the Dock.
    private func becomeRegular() {
        NSApp.setActivationPolicy(.regular)
    }

    /// A new window of ours opens centred on the display the user works on: the one with the mouse pointer
    /// (NSWindow.center() would always pick the screen with the menu bar).
    private func placeOnActiveDisplay(_ window: NSWindow) {
        let screens = NSScreen.screens.map { (frame: $0.frame, visible: $0.visibleFrame) }
        guard let frame = WindowDisplay.centered(window.frame.size, pointer: NSEvent.mouseLocation, screens: screens)
        else { window.center(); return }
        window.setFrameOrigin(frame.origin)
    }

    /// Brings an existing window forward where the user left it (it was placed when created).
    private func present(_ window: NSWindow?) {
        becomeRegular()
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Settings
    /// True when the app may quit now; with unsaved changes in Settings it shows the window, asks, and answers
    /// NSApp.reply(toApplicationShouldTerminate:) itself.
    func shouldQuit() -> Bool {
        guard let ctrl = settings, ctrl.hasUnsavedChanges, let win = settingsWindow else { return true }
        present(win)
        ctrl.askToSave(in: win) { quit in NSApp.reply(toApplicationShouldTerminate: quit) }
        return false
    }

    func showSettings(section: SettingsController.Section? = nil) {
        Log.info("Settings opened")
        becomeRegular()
        loadConfig(force: true)
        ShellRunner.shared.resolveEnvironment()  // the user may have changed their shell setup since launch
        if settingsWindow == nil {
            let win = NSWindow(
                contentRect: NSRect(origin: .zero, size: SettingsController.size),
                styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            win.title = "HUD Launcher Settings"
            win.isReleasedWhenClosed = false
            let ctrl = SettingsController()
            ctrl.load(global: global, items: items, globalCommands: globalCommands, problems: store.problems)
            ctrl.recorder = self.interceptor
            ctrl.onOpenWelcome = { [weak self] in self?.showWelcome() }
            ctrl.onSave = { [weak self] snapshot in
                guard let self = self else { return "HUD Launcher is quitting." }
                self.global = snapshot.global
                self.items = snapshot.items
                self.globalCommands = snapshot.globalCommands
                let failure = self.saveConfig()
                self.welcome?.refresh()
                return failure
            }
            win.contentViewController = ctrl
            win.delegate = ctrl  // closing with unsaved changes asks first
            placeOnActiveDisplay(win)
            settingsWindow = win
            settings = ctrl
            // Don't leave hotkeys suspended if the user walks away mid-recording.
            settingsResignObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification, object: win, queue: .main
            ) { _ in
                ctrl.stopRecording()
            }
            settingsCloseObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: win, queue: .main
            ) { [weak self] _ in
                Log.info("Settings closed")
                ctrl.stopRecording()
                self?.settingsPollTimer?.invalidate()
                self?.settingsPollTimer = nil
                self?.settingsWindow = nil
                self?.settings = nil
                self?.updateActivationPolicy()
                for observer in [self?.settingsCloseObserver, self?.settingsResignObserver].compactMap({ $0 }) {
                    NotificationCenter.default.removeObserver(observer)
                }
                self?.settingsCloseObserver = nil
                self?.settingsResignObserver = nil
            }
            settingsPollTimer = Timer.scheduledTimer(
                withTimeInterval: AppController.settingsPollInterval, repeats: true
            ) { [weak self, weak ctrl] _ in
                ctrl?.refreshAccessibility()  // the permission may be granted while Settings is open
                guard let self = self, ctrl != nil, self.store.changedOnDisk else { return }
                Log.info("Config changed on disk while Settings is open: reloading")
                self.loadConfig()  // also hands the new content to Settings
            }
        }
        if let section = section { settings?.select(section) }
        present(settingsWindow)
    }
}
