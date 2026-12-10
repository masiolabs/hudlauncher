import AppKit

#if CL_DEV

    // MARK: - Dev hooks
    /// Commands that UI-automation scripts send to the dev instance, as distributed notifications named
    /// `DevHooks.notification` with the command as the object: "open-settings", "open-welcome", "open-help",
    /// "open-about", "reload-config", "toggle-service" (the tray's Stop/Start Service), "dump-menu" (writes the tray
    /// menu items to the log), "look-dark" / "look-light" / "look-system" (our windows' look for on-screen checks of
    /// both looks without touching the Mac's own setting; the release app always follows the system).
    ///
    /// Compiled only into the dev build (`-D CL_DEV`, set by the dev flavour of package.sh): release builds have no
    /// observer and no way to drive the app from outside.
    /// Why: on macOS 27 the status item is not an accessibility element of the app (AXExtrasMenuBar is nil), so the
    /// tray menu cannot be opened without clicking screen coordinates, which the scripts deliberately avoid.
    enum DevHooks {
        static let notification = Notification.Name("com.cyber.launcher.dev.command")
        private static var observer: NSObjectProtocol?

        static func install(
            openSettings: @escaping () -> Void, openWindow: @escaping (String) -> Void,
            reloadConfig: @escaping () -> Void,
            toggleService: @escaping () -> Void, dumpMenu: @escaping () -> Void
        ) {
            guard observer == nil else { return }
            observer = DistributedNotificationCenter.default().addObserver(
                forName: notification, object: nil,
                queue: .main
            ) { note in
                let command = note.object as? String ?? ""
                Log.debug("Dev hook: \(command)")
                switch command {
                case "open-settings": openSettings()
                case "open-welcome": openWindow("welcome")
                case "open-help": openWindow("help")
                case "open-about": openWindow("about")
                case "reload-config": reloadConfig()
                case "toggle-service": toggleService()
                case "dump-menu": dumpMenu()
                case "look-dark": NSApp.appearance = NSAppearance(named: .darkAqua)
                case "look-light": NSApp.appearance = NSAppearance(named: .aqua)
                case "look-system": NSApp.appearance = nil
                default: Log.warning("Dev hook: unknown command '\(command)'")
                }
            }
            Log.debug("Dev hooks installed (\(notification.rawValue))")
        }
    }
#endif
