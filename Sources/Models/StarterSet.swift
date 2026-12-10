import Foundation

// MARK: - Starter set
/// The HUD commands a newcomer gets on the first launch, listed in Welcome with a checkbox each. Every entry works on
/// a stock Mac (apps that ship with macOS, stock keys) and none of them is a shell command, so a first config holds
/// no code. All entries are added to the config on the first launch; unchecking one in Welcome removes it again.
enum StarterSet {
    struct Group {
        let title: String
        let items: [HUDCommand]
    }

    static let groups: [Group] = [
        Group(
            title: "Apps",
            items: [
                app("f", "Finder"), app("s", "Safari"), app("t", "Terminal"), app(",", "System Settings"),
            ]),
        Group(
            title: "Windows",
            items: [
                window("left", .left), window("right", .right), window("up", .top), window("down", .bottom),
                window("m", .maximize), window("shift+f", .fullscreen),
            ]),
        Group(
            title: "Shortcuts",
            items: [HUDCommand(key: "4", label: "Screenshot area", type: "keys", value: "cmd+shift+4")]),
    ]

    static var items: [HUDCommand] { groups.flatMap(\.items) }

    /// True when `items` holds this starter entry (same key, action type and value).
    static func contains(_ entry: HUDCommand, in items: [HUDCommand]) -> Bool {
        items.contains { matches($0, entry) }
    }

    /// `items` with `entry` added (`on`) or removed. Adding keeps a command the user already has on that key (the
    /// entry is then left out); removing takes away only the starter command itself, not another one on its key.
    static func setting(_ entry: HUDCommand, on: Bool, in items: [HUDCommand]) -> [HUDCommand] {
        if on {
            let taken = items.contains { Hotkey($0.key) != nil && Hotkey($0.key) == Hotkey(entry.key) }
            return taken ? items : items + [entry]
        }
        return items.filter { !matches($0, entry) }
    }

    private static func matches(_ a: HUDCommand, _ b: HUDCommand) -> Bool {
        Hotkey(a.key) == Hotkey(b.key) && a.type == b.type && a.value == b.value
    }

    private static func app(_ key: String, _ name: String) -> HUDCommand {
        HUDCommand(key: key, label: name, type: ActionType.app.rawValue, value: name, iconPath: nil)
    }

    private static func window(_ key: String, _ command: WindowCommand) -> HUDCommand {
        HUDCommand(key: key, label: command.title, type: ActionType.window.rawValue, value: command.rawValue)
    }
}

// MARK: - First run
enum FirstRun {
    /// A launch is the first one when nothing is at the config path: no file, no symbolic link (even one whose
    /// target is missing, such as a dotfiles repo not cloned yet). An empty or unreadable config is not a first run.
    static func isFirstRun(config url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path)) == nil
    }
}
