import Cocoa
import Carbon

// MARK: - Secure Input
/// Secure Keyboard Input: while any app holds it, macOS hides keystrokes from every event tap.
/// This works out who most likely holds it, for the tray status and the hotkey recorder.
enum SecureInput {
    /// Apps known to hold Secure Keyboard Input for long periods (locked database / password prompt).
    private static let suspects: [String: String] = [
        "org.keepassxc.keepassxc": "KeePassXC",
        "com.1password.1password": "1Password",
        "com.agilebits.onepassword7": "1Password 7",
        "com.bitwarden.desktop": "Bitwarden",
        "com.lastpass.LastPass": "LastPass",
        "com.dashlane.dashlanephonefinal": "Dashlane",
    ]
    /// Apps that turn Secure Keyboard Input on by design while they are in front (a terminal's secure entry).
    private static let whileFront: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "org.alacritty", "com.github.wez.wezterm",
        "net.kovidgoyal.kitty",
    ]

    /// Whether some app holds Secure Keyboard Input right now.
    static var isOn: Bool { IsSecureEventInputEnabled() }

    /// The apps that draw the lock screen; while one of them is in front, the locked session holds Secure Input.
    private static let lockScreen: Set<String> = ["com.apple.loginwindow", "com.apple.ScreenSaver.Engine"]

    /// Who holds Secure Keyboard Input, as the tray and the recorder name it.
    static func suspect() -> String? {
        let managers = NSWorkspace.shared.runningApplications.compactMap { app in
            app.bundleIdentifier.flatMap { suspects[$0] }
        }
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        let locked =
            (session?["CGSSessionScreenIsLocked"] as? Bool) == true
            || lockScreen.contains(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "")
        var holder: Holder?
        if let pid = session?["kCGSSessionSecureInputPID"] as? Int, pid > 0, pid != Int(getpid()) {
            let owner = NSRunningApplication(processIdentifier: pid_t(pid))
            var name = owner?.localizedName
            if name == nil {
                var buffer = [CChar](repeating: 0, count: 256)
                proc_name(Int32(pid), &buffer, UInt32(buffer.count))
                name = String(cString: buffer)
            }
            holder = Holder(bundle: owner?.bundleIdentifier ?? "", name: name ?? "", isActive: owner?.isActive == true)
        }
        return describe(screenLocked: locked, holder: holder, managers: managers)
    }

    /// The process macOS reports as the holder.
    struct Holder: Equatable {
        var bundle: String
        var name: String
        var isActive: Bool
    }

    /// Who most likely holds Secure Input. A locked screen holds it itself: no other app is blamed then. macOS
    /// reports the frontmost app as the owner while Secure Input is stuck, so the reported holder is trusted when it
    /// is a known holder (a terminal with secure entry, a password manager) or is not in front; otherwise running
    /// password managers are the better guess.
    static func describe(screenLocked: Bool, holder: Holder?, managers: [String]) -> String? {
        let guess = managers.isEmpty ? nil : managers.joined(separator: ", ")
        if screenLocked || lockScreen.contains(holder?.bundle ?? "") { return "the lock screen" }
        guard let holder = holder else { return guess }
        let knownHolder = whileFront.contains(holder.bundle) || suspects[holder.bundle] != nil
        if !knownHolder, holder.isActive, guess != nil { return guess }
        return holder.name.isEmpty ? guess : holder.name
    }
}
