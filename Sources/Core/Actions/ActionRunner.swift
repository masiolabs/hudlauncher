import Cocoa

// MARK: - Action runner
/// Runs an entry's action: opens an app, runs a shell command, presses keys, or moves or focuses a window.
enum ActionRunner {
    /// Marks events we post ourselves so the interceptor lets them through untouched.
    static let syntheticEventMarker: Int64 = 0x43594252  // "CYBR"
    private static let keyQueue = DispatchQueue(label: "hudlauncher.keys")
    private static let postLock = NSLock()
    private static var lastPost = Date.distantPast
    /// How long after a post `recentlyPostedKeys` stays true.
    private static let recentPostWindow: TimeInterval = 0.15
    /// Pause between a key's down and up events (10 ms), as a real key press has.
    private static let keyPressGap: useconds_t = 10_000
    /// NSSystemDefined media-key events: subtype NX_SUBTYPE_AUX_CONTROL_BUTTONS, key state NX_KEYDOWN / NX_KEYUP.
    private static let auxControlButtonsSubtype: Int16 = 8
    private static let nxKeyDown: Int32 = 0xa
    private static let nxKeyUp: Int32 = 0xb

    /// True right after we posted keystrokes; Carbon hotkeys can't tell synthetic events apart,
    /// so this keeps a "keys" action from triggering our own commands (and looping).
    static var recentlyPostedKeys: Bool { postLock.withLock { Date().timeIntervalSince(lastPost) < recentPostWindow } }

    /// `target` is the app that was in front before the HUD opened (window actions act on its window);
    /// nil means the app in front now (global keys).
    static func perform(_ item: HUDCommand, target: NSRunningApplication? = nil) {
        Log.info("Action \(item.type): \(item.label)")
        switch dispatch(for: item.type) {
        case .window: WindowMover.perform(item.value, app: target)
        case .app: launchApp(item)
        case .shell: runShell(item)
        case .keys: keyQueue.async { postKeystroke(item.value) }
        case .unknown: Log.warning("Unknown action type: \(item.type)")
        }
    }

    /// What `perform` does for an action type.
    enum Dispatch: Equatable { case window, app, shell, keys, unknown }

    static func dispatch(for type: String) -> Dispatch {
        switch ActionType(rawValue: type) {
        case .window?: return .window
        case .app?: return .app
        case .shell?: return .shell
        case .keys?: return .keys
        case nil: return .unknown
        }
    }

    // MARK: - Apps
    private static func launchApp(_ item: HUDCommand) {
        // The path picked in Settings wins over a lookup by name, but only when it is an app (an icon path written
        // by hand may point at an image).
        let url =
            item.iconPath.flatMap { AppCatalog.classify($0) == .app ? URL(fileURLWithPath: $0) : nil }
            ?? AppCatalog.appURL(for: item.value)
        guard let appURL = url else {
            Log.warning("App not found locally, falling back to `open -a`: \(item.value)")
            run(executable: "/usr/bin/open", arguments: ["-a", item.value])
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: appURL, configuration: config) { _, error in
            if let error = error { Log.error("Failed to open \(appURL.path): \(error.localizedDescription)") }
        }
    }

    // MARK: - Shell
    /// In the user's login shell; the result is kept per command (ShellRunner) and shown in Settings. The log names
    /// the command by its label only: its text and output may hold secrets.
    private static func runShell(_ item: HUDCommand) {
        ShellRunner.shared.run(item.value) { result in
            if result.exitCode != 0 { Log.warning("Shell command «\(item.label)» exited \(result.exitCode)") }
        }
    }

    private static func run(executable: String, arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        do { try process.run() } catch { Log.error("Failed to run \(executable): \(error.localizedDescription)") }
    }

    // MARK: - Keys
    static func postKeystroke(_ sequence: String) {
        Log.debug("Posting keys \(sequence)")
        let code: Int64, flags: CGEventFlags
        switch keystroke(for: sequence) {
        case .media(let media)?:
            postMediaKey(media)
            return
        case .key(let c, let f)?:
            code = c; flags = f
        case nil:
            Log.warning("Unknown key sequence: \(sequence)")
            return
        }
        let source = CGEventSource(stateID: .hidSystemState)
        source?.userData = syntheticEventMarker
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: false)
        else {
            Log.error("Could not create key events for \(sequence); nothing posted")
            return
        }
        for event in [down, up] {
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: syntheticEventMarker)
        }

        postLock.withLock { lastPost = Date() }
        down.post(tap: .cghidEventTap)
        usleep(keyPressGap)
        up.post(tap: .cghidEventTap)
        postLock.withLock { lastPost = Date() }
    }

    /// What `postKeystroke` posts for a Press keys sequence: a media key (modifiers ignored), or a key code with its
    /// modifier flags; nil when the sequence cannot be read or names no key with a key code.
    enum Keystroke: Equatable { case media(Int32), key(code: Int64, flags: CGEventFlags) }

    static func keystroke(for sequence: String) -> Keystroke? {
        guard let hotkey = Hotkey(sequence) else { return nil }
        if let media = KeyCodes.mediaKeys[hotkey.key] {
            return .media(media)
        }
        guard let code = KeyCodes.code(for: hotkey.key) else {
            return nil
        }
        return .key(code: code, flags: hotkey.cgFlags.union(hardwareFlags(for: hotkey.key)))
    }

    /// The flags a real keyboard puts on a key by itself: fn on the arrows, F-keys and Home/End/PgUp/PgDn/forward
    /// delete, plus the numeric-pad flag on the arrows. macOS does not add them to a posted event, and its own
    /// shortcuts on such keys are registered with them: a posted ctrl+Down without fn does not open "Application
    /// windows" (App Exposé), with fn it does (probe 2026-12-08).
    static func hardwareFlags(for key: String) -> CGEventFlags {
        guard KeyCodes.fnImplicitKeys.contains(key) else { return [] }
        return ["left", "right", "up", "down"].contains(key)
            ? [.maskSecondaryFn, .maskNumericPad] : [.maskSecondaryFn]
    }

    /// Presses a media key (NX_KEYTYPE_*) like the hardware does: an NSSystemDefined event, subtype
    /// NX_SUBTYPE_AUX_CONTROL_BUTTONS, key down then key up. The same events, posted from a standalone test
    /// program, changed the volume on macOS 27.
    static func postMediaKey(_ key: Int32) {
        Log.debug("Posting media key \(key)")
        postLock.withLock { lastPost = Date() }
        for down in [true, false] {
            let keyState = down ? nxKeyDown : nxKeyUp
            let flags = UInt(keyState << 8)
            let data1 = Int((key << 16) | (keyState << 8))
            guard
                let event = NSEvent.otherEvent(
                    with: .systemDefined, location: .zero,
                    modifierFlags: NSEvent.ModifierFlags(rawValue: flags),
                    timestamp: 0, windowNumber: 0, context: nil,
                    subtype: auxControlButtonsSubtype, data1: data1, data2: -1)
            else {
                Log.error("Could not create a media key event for \(key); nothing posted")
                return
            }
            event.cgEvent?.post(tap: .cghidEventTap)
            usleep(keyPressGap)
        }
        postLock.withLock { lastPost = Date() }
    }
}
