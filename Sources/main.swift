import Cocoa

// MARK: - App delegate
/// The menu bar app: the tray menu and its status line, and the wiring between the key interceptor and the app
/// controller.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var interceptor: KeyInterceptor?
    private var statusItem: NSStatusItem?
    /// Shown from code on a tray click (`trayClicked`), not attached to the status item: see TrayClick.
    private let trayMenu = NSMenu()
    private let controller = AppController()
    private let statusMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let statusSeparator = NSMenuItem.separator()
    private let permissionItem = NSMenuItem(
        title: "Open Permission Settings", action: #selector(openPermissionSettings), keyEquivalent: "")
    private let serviceItem = NSMenuItem(title: "Stop Service", action: #selector(toggleService), keyEquivalent: "")

    func resourcePath(_ name: String, _ ext: String) -> String {
        if let path = Bundle.main.path(forResource: name, ofType: ext) { return path }
        return "Resources/\(name).\(ext)"
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        controller.hud.prepare()  // before any window of ours makes the app regular
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let icon = AppIcons.tray(resourcePath: { self.resourcePath($0, "png") }) {
            statusItem?.button?.image = icon
        } else {
            statusItem?.button?.title = "✦"
        }

        statusItem?.button?.target = self
        statusItem?.button?.action = #selector(trayClicked)
        statusItem?.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        let menu = trayMenu
        menu.autoenablesItems = false
        statusMenuItem.isEnabled = false
        for entry in TrayMenu.layout(donationTitle: AppLinks.donationTitle()) { menu.addItem(menuItem(entry)) }
        setStatusMessage(nil)
        NSApp.mainMenu = mainMenu()

        // Before anything writes the config: no config file means a newcomer.
        let firstRun = FirstRun.isFirstRun(config: AppPaths.config)
        let interceptor = KeyInterceptor()
        self.interceptor = interceptor
        controller.interceptor = interceptor
        interceptor.onAction = { [weak self] action in self?.controller.run(action) }
        interceptor.isHUDVisible = { [weak self] in self?.controller.hud.isVisible == true }
        interceptor.onForceCloseHUD = { [weak self] in self?.controller.closeHUD() }
        if firstRun { controller.writeStarterConfig() } else { controller.pushConfig() }
        interceptor.onStatusChange = { [weak self] status in self?.render(status) }
        #if CL_DEV
            DevHooks.install(
                openSettings: { [weak self] in self?.openSettings() },
                openWindow: { [weak self] name in
                    switch name {
                    case "welcome": self?.openWelcome()
                    case "help": self?.openHelp()
                    case "about": self?.openAbout()
                    default: Log.warning("Dev hook: unknown window '\(name)'")
                    }
                },
                reloadConfig: { [weak self] in self?.controller.loadConfig(force: true) },
                toggleService: { [weak self] in self?.toggleService() },
                dumpMenu: { [weak self] in self?.dumpMenu() })
        #endif
        // Without the permission the service waits for it (no tap, so input is never touched); the system prompt
        // helps the user grant it. The interceptor starts by itself once it is granted. On the first launch there is
        // no prompt: Welcome explains the permission first, and its button opens the settings pane.
        if firstRun {
            // After launching finishes: ordered front inside applicationDidFinishLaunching, the window did not reach
            // the screen (seen on the dev instance, 2026-12-06).
            DispatchQueue.main.async { [weak self] in self?.controller.showWelcome() }
        } else {
            controller.requestAccessibility()
        }
        interceptor.launch()
    }

    /// The tray menu item for an entry of `TrayMenu.layout`; the status line, permission and service items are kept
    /// as properties because `render` changes them.
    private func menuItem(_ entry: TrayMenu.Entry) -> NSMenuItem {
        func item(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
            NSMenuItem(title: title, action: action, keyEquivalent: key)
        }
        switch entry {
        case .status: return statusMenuItem
        case .permission: return permissionItem
        case .statusSeparator: return statusSeparator
        case .settings: return item("Settings…", #selector(openSettings), ",")
        case .help: return item("Help", #selector(openHelp))
        case .welcome: return item("Welcome…", #selector(openWelcome))
        case .about: return item("About HUD Launcher", #selector(openAbout))
        case .donation(let title): return item(title, #selector(openDonation))
        case .openLog: return item("Open Log", #selector(openLog))
        case .service: return serviceItem
        case .quit: return item("Quit", #selector(NSApplication.terminate(_:)), "q")
        case .separator: return .separator()
        }
    }

    /// The menu bar shown while a window of ours is open (the app is regular then). Without it ⌘C, ⌘A, ⌘F and ⌘W do
    /// nothing in Help, About and Welcome: text views and windows get these keys only as menu key equivalents.
    private func mainMenu() -> NSMenu {
        let main = NSMenu()
        func submenu(_ title: String, _ items: [NSMenuItem]) {
            let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            holder.submenu = menu
            main.addItem(holder)
        }
        func item(_ title: String, _ action: Selector, _ key: String, target: AnyObject? = nil) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.target = target
            return i
        }
        submenu(
            "HUD Launcher",
            [
                item("About HUD Launcher", #selector(openAbout), "", target: self),
                .separator(),
                item("Settings…", #selector(openSettings), ",", target: self),
                .separator(),
                item("Quit HUD Launcher", #selector(NSApplication.terminate(_:)), "q"),
            ])
        let find = item("Find…", #selector(NSResponder.performTextFinderAction(_:)), "f")
        find.tag = NSTextFinder.Action.showFindInterface.rawValue
        submenu(
            "Edit",
            [
                item("Cut", #selector(NSText.cut(_:)), "x"),
                item("Copy", #selector(NSText.copy(_:)), "c"),
                item("Paste", #selector(NSText.paste(_:)), "v"),
                item("Select All", #selector(NSText.selectAll(_:)), "a"),
                .separator(),
                find,
            ])
        submenu("Window", [item("Close", #selector(NSWindow.performClose(_:)), "w")])
        submenu("Help", [item("HUD Launcher Help", #selector(openHelp), "?", target: self)])
        return main
    }

    private func render(_ status: KeyInterceptor.Status) {
        let running = status.service.isRunning
        serviceItem.title = status.service == .stoppedByUser ? "Start Service" : "Stop Service"
        serviceItem.isEnabled = status.service != .noPermission
        permissionItem.isHidden = status.service != .noPermission
        statusItem?.button?.appearsDisabled = !running
        switch status.service {
        case .stoppedByUser:
            setStatusMessage("Service stopped: hotkeys are off")
            return
        case .noPermission:
            setStatusMessage(
                "⚠︎ Stopped: no Accessibility permission",
                tooltip:
                    "HUD Launcher needs Accessibility to see keys and mouse buttons. It starts by itself once the permission is granted."
            )
            return
        case .paused:
            setStatusMessage("⚠︎ Paused: macOS kept disabling the event tap, retrying soon")
            return
        case .running:
            break
        }
        if status.secureInput {
            let suspect = status.secureInputSuspect.map { " – likely \($0)" } ?? ""
            setStatusMessage(
                "⚠︎ Secure Input on\(suspect): keyboard trigger blocked",
                tooltip:
                    "An app enabled Secure Keyboard Input (password field, or a password manager with a locked database), so macOS hides keystrokes from HUD Launcher. The mouse trigger still works. Unlock/close that app's password prompt to restore keyboard triggers."
            )
        } else if !status.tapActive {
            setStatusMessage("⚠︎ Event tap inactive, recovering…")
        } else {
            setStatusMessage(nil)
        }
    }

    private func setStatusMessage(_ message: String?, tooltip: String? = nil) {
        statusMenuItem.title = message ?? ""
        statusMenuItem.toolTip = tooltip
        statusMenuItem.isHidden = message == nil
        statusSeparator.isHidden = message == nil
        statusItem?.button?.toolTip = message.map { "HUD Launcher: \($0)" } ?? "HUD Launcher"
    }

    /// Quitting with unsaved changes in Settings asks Save / Discard / Cancel first, like closing the window.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        controller.shouldQuit() ? .terminateNow : .terminateLater
    }

    @objc func openSettings() { controller.showSettings() }
    /// A window of ours open on another Space comes forward; otherwise the menu shows under the icon. Popped up
    /// from code because a menu attached to the status item never shows over another app's full-screen Space while
    /// the app is regular (measured on macOS 27, 2026-12-06).
    @objc func trayClicked() {
        if controller.bringHiddenWindowForward() { return }
        // Attached only for this click, so the system places the menu under the icon as usual.
        statusItem?.menu = trayMenu
        statusItem?.button?.performClick(nil)
        statusItem?.menu = nil
    }
    @objc func openHelp() { controller.showSettings(section: .help) }
    @objc func openWelcome() { controller.showWelcome() }
    @objc func openAbout() { controller.showAbout() }
    @objc func openDonation() { if let url = AppLinks.donation { NSWorkspace.shared.open(url) } }
    @objc func openPermissionSettings() {
        NSWorkspace.shared.open(AppPaths.accessibilitySettings!)
    }
    #if CL_DEV
        /// Dev hook "dump-menu": logs the visible tray menu items. The status item cannot be reached through
        /// Accessibility, so scripts read the menu from the log instead.
        private func dumpMenu() {
            let items =
                trayMenu.items.filter { !$0.isHidden && !$0.isSeparatorItem }
                .map { $0.isEnabled ? $0.title : "(\($0.title))" } ?? []
            Log.info(
                "Tray menu: \(items.joined(separator: " | ")); icon dimmed: \(statusItem?.button?.appearsDisabled == true)"
            )
            if let frame = statusItem?.button?.window?.frame, let screen = NSScreen.screens.first {
                // Global top-left coordinates of the icon's centre, for a click test.
                Log.info("Tray icon centre: \(Int(frame.midX)),\(Int(screen.frame.maxY - frame.midY))")
            }
        }
    #endif
    @objc func toggleService() {
        guard let interceptor = interceptor else { return }
        if interceptor.serviceState == .stoppedByUser { interceptor.startService() } else { interceptor.stopService() }
    }
    @objc func openLog() { NSWorkspace.shared.open(AppPaths.log) }
}

// Before the first log line: the log itself may be one of the files to move.
let migrated = AppPaths.homeOverride == nil ? AppPaths.migrateLegacyFiles(in: AppPaths.userHome) : []
let app = NSApplication.shared
NSSetUncaughtExceptionHandler { exception in
    Log.error("Fatal exception: \(exception)\nStack trace:\n\(exception.callStackSymbols.joined(separator: "\n"))")
    Logger.shared.flush()
}
let delegate = AppDelegate()
app.delegate = delegate
if let appIcon = NSImage(contentsOfFile: delegate.resourcePath("app-icon", "png")) {
    app.applicationIconImage = appIcon
}
Log.info("Session started; config \(AppPaths.config.path), log \(AppPaths.log.path)")
if !migrated.isEmpty { Log.info("Moved files of the old name to the new one: \(migrated.joined(separator: ", "))") }
app.run()
