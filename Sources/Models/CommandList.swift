import Foundation

// MARK: - Command list
/// One row of the HUD commands / Global keys list in Settings; `index` is the entry's position in the config array.
struct CommandRow: Equatable {
    let index: Int
    let label: String
    let type: String
    let value: String
    let key: String
    let iconPath: String?
}

struct CommandGroup: Equatable {
    let title: String
    /// The action type of the group's rows; "other" for the group of unknown types.
    let type: String
    let rows: [CommandRow]
}

/// Builds the grouped, searchable list Settings shows.
enum CommandList {
    /// What a nameless entry is called in the list, the editor header, the HUD and the delete prompt.
    static let untitled = "Untitled"
    /// The name older versions gave a new entry; still replaced when an app or a window command is picked.
    static let legacyNewEntryLabel = "New command"

    static func displayName(_ label: String) -> String {
        label.trimmingCharacters(in: .whitespaces).isEmpty ? untitled : label
    }

    /// The name is still a placeholder (empty or the old default): picking an app or a window command may fill it.
    static func isPlaceholderName(_ label: String) -> Bool {
        let trimmed = label.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty || trimmed == legacyNewEntryLabel
    }

    /// Sections in the HUD's order (Apps, Windows, Shortcuts, Shell); unknown types go to "Other" at the end.
    static let groupOrder: [(type: String, title: String)] = [ActionType.app, .window, .keys, .shell].map {
        (type: $0.rawValue, title: $0.groupTitle)
    }

    static func groups(items: [HUDCommand], search: String = "") -> [CommandGroup] {
        group(items.enumerated().map { row(index: $0, $1) }, search: search)
    }

    /// The list row of the entry at `index`: its icon is `iconPath`, else the app an Open app entry resolves to.
    static func row(index: Int, _ item: HUDCommand) -> CommandRow {
        CommandRow(
            index: index, label: item.label, type: item.type, value: item.value, key: item.key,
            iconPath: item.iconPath ?? appPath(type: item.type, value: item.value))
    }

    // MARK: - Tabs (HUD commands)
    /// The tabs of HUD commands, in the HUD's order: Apps, Windows, Shortcuts, Shell.
    static let tabs: [ActionType] = [.app, .window, .keys, .shell]

    /// The commands of one tab (one action type), in config order.
    static func rows(items: [HUDCommand], tab: ActionType) -> [CommandRow] {
        items.enumerated().filter { $0.element.type == tab.rawValue }.map { row(index: $0, $1) }
    }

    /// How many commands each tab holds.
    static func counts(items: [HUDCommand]) -> [ActionType: Int] {
        Dictionary(uniqueKeysWithValues: tabs.map { tab in (tab, items.filter { $0.type == tab.rawValue }.count) })
    }

    /// The tab HUD commands opens on: the one used last in this session, else the first that has commands, else Apps.
    static func initialTab(items: [HUDCommand], lastUsed: ActionType?) -> ActionType {
        if let last = lastUsed { return last }
        return tabs.first { tab in items.contains { $0.type == tab.rawValue } } ?? .app
    }

    /// A new entry of `type`: no name and no key yet; a window command starts as Left half, named so.
    static func newEntry(_ type: ActionType) -> HUDCommand {
        guard type == .window else { return HUDCommand(key: "", label: "", type: type.rawValue, value: "") }
        let command = WindowCommand.left
        return HUDCommand(key: "", label: command.title, type: type.rawValue, value: command.rawValue)
    }

    /// What a row shows on the right, besides its name: a window command's title when the name is another, the keys
    /// a shortcut presses, the start of a shell command; nothing for an app.
    static func detail(_ row: CommandRow) -> String? {
        switch ActionType(rawValue: row.type) {
        case .window?:
            guard let title = WindowCommand(rawValue: row.value)?.title else { return row.value }
            return row.label.trimmingCharacters(in: .whitespaces) == title ? nil : title
        case .keys?:
            let keys = compactDisplay(row.value) ?? row.value.trimmingCharacters(in: .whitespacesAndNewlines)
            return keys.isEmpty ? nil : keys
        case .shell?:
            let line = row.value.split(separator: "\n").first.map(String.init) ?? ""
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            return trimmed.isEmpty || trimmed == row.label.trimmingCharacters(in: .whitespaces) ? nil : trimmed
        case .app?, nil:
            return nil
        }
    }

    /// `key` is the command's trigger; `iconPath` is the app's path for Open app commands.
    static func groups(commands: [GlobalKey], search: String = "") -> [CommandGroup] {
        let rows = commands.enumerated().map { i, command in
            CommandRow(
                index: i, label: command.label, type: command.type, value: command.value, key: command.trigger,
                iconPath: appPath(type: command.type, value: command.value))
        }
        return group(rows, search: search)
    }

    /// The action column: "Open app", "Press keys ⌃⌥⇧⌘K", "Run shell"; an unknown type is shown as is.
    static func actionSummary(type: String, value: String) -> String {
        switch ActionType(rawValue: type) {
        case .app?: return ActionType.app.title
        case .shell?: return ActionType.shell.title
        case .window?: return ActionType.window.title + ": " + (WindowCommand(rawValue: value)?.title ?? value)
        case .keys?:
            let keys = compactDisplay(value) ?? value.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = ActionType.keys.title
            return keys.isEmpty ? title : "\(title) \(keys)"
        case nil: return type
        }
    }

    /// `⌃⌥⇧⌘K`, `⌘Space`, `Volume Up`: modifier symbols without spaces, then the key's name.
    static func compactDisplay(_ keys: String) -> String? {
        guard let hotkey = Hotkey(keys) else { return nil }
        // A word symbol (fn) keeps a space before the key.
        let mods = hotkey.orderedModifiers.map { $0.symbol.count > 1 ? $0.symbol + " " : $0.symbol }.joined()
        return mods + KeyCodes.displayName(hotkey.key)
    }

    private static func appPath(type: String, value: String) -> String? {
        guard ActionType(rawValue: type) == .app, !value.isEmpty else { return nil }
        return AppCatalog.appURL(for: value)?.path
    }

    private static func group(_ rows: [CommandRow], search: String) -> [CommandGroup] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let shown = query.isEmpty ? rows : rows.filter { matches($0, query) }
        let known = Set(groupOrder.map { $0.type })
        var groups = groupOrder.compactMap { type, title -> CommandGroup? in
            let inGroup = shown.filter { $0.type == type }
            return inGroup.isEmpty ? nil : CommandGroup(title: title, type: type, rows: inGroup)
        }
        let other = shown.filter { !known.contains($0.type) }
        if !other.isEmpty { groups.append(CommandGroup(title: "Other", type: "other", rows: other)) }
        return groups
    }

    /// Name, value, key as written, or key as shown (spaced or compact).
    private static func matches(_ row: CommandRow, _ query: String) -> Bool {
        var fields = [row.label, row.value, row.key]
        if let hotkey = Hotkey(row.key) { fields.append(hotkey.display); fields.append(hotkey.string) }
        if let compact = compactDisplay(row.key) { fields.append(compact) }
        return fields.contains { $0.lowercased().contains(query) }
    }
}
