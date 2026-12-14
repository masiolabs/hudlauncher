import Foundation

// MARK: - Settings model
/// What the Settings window edits: a draft of the config's three parts plus the problems of the last read.
/// Sections change the draft and call `changed`; only Save writes it, and Discard returns it to the last save.
final class SettingsModel {
    var global = GlobalConfig()
    var items: [HUDCommand] = []
    var globalCommands: [GlobalKey] = []
    /// Problems of the last config read (ConfigRoot.problems), shown as a banner.
    var problems: [String] = []

    /// The config's three parts as written (a trigger row never recorded is not part of it).
    struct Snapshot: Equatable {
        var global: GlobalConfig
        var items: [HUDCommand]
        var globalCommands: [GlobalKey]
    }

    /// The config as last loaded or saved: what the file holds and the HUD uses.
    private(set) var saved = Snapshot(global: GlobalConfig(), items: [], globalCommands: [])

    /// The draft as it would be written.
    var current: Snapshot {
        var g = global
        g.triggers = g.triggers.filter { !$0.isEmpty }
        return Snapshot(global: g, items: items, globalCommands: globalCommands)
    }

    /// True while the draft differs from the last save.
    var isDirty: Bool { current != saved }

    /// Called on every change; `immediate` is false while the user is typing.
    var onChange: ((_ immediate: Bool) -> Void)?
    /// Called when a change touched another section (a hotkey moved by "Use anyway").
    var onOtherSectionsChanged: (() -> Void)?

    func changed(immediate: Bool = true) { onChange?(immediate) }

    /// Puts a freshly read config into the draft and takes it as the last save.
    func load(global: GlobalConfig, items: [HUDCommand], globalCommands: [GlobalKey], problems: [String]) {
        self.global = global
        self.items = items
        self.globalCommands = globalCommands
        self.problems = problems
        saved = current
    }

    /// Writes the draft with `write`; it becomes the last save only when the write did not throw.
    func save(_ write: (Snapshot) throws -> Void) throws {
        let draft = current
        try write(draft)
        saved = draft
    }

    /// Returns the draft to the last save.
    func discard() {
        global = saved.global
        items = saved.items
        globalCommands = saved.globalCommands
    }

    /// Takes `snapshot` (the file, changed on disk) as the last save, keeping the draft: the draft is then compared
    /// with the file, and Discard returns to it.
    func rebase(_ snapshot: Snapshot, problems: [String]) {
        saved = snapshot
        self.problems = problems
    }

    /// True when `snapshot` (a config read from disk) is what was last loaded or saved.
    func isSaved(_ snapshot: Snapshot) -> Bool { snapshot == saved }

    enum Kind { case hud, global }

    /// HUD commands and global keys as one shape (`key` holds a global key's trigger).
    func entries(_ kind: Kind) -> [HUDCommand] {
        switch kind {
        case .hud: return items
        case .global:
            return globalCommands.map { cmd in
                guard cmd.actionType == .app else {
                    return HUDCommand(key: cmd.trigger, label: cmd.label, type: cmd.type, value: cmd.value)
                }
                // A global key has no icon path: a picked app its name does not find is kept as its path in value.
                // The editor shows it like a HUD command: the app's name, and the path as its icon.
                if AppCatalog.classify(cmd.value) == .app {
                    let path = NSString(string: cmd.value.trimmingCharacters(in: .whitespaces)).expandingTildeInPath
                    return HUDCommand(
                        key: cmd.trigger, label: cmd.label, type: cmd.type, value: SettingsModel.appName(path),
                        iconPath: path)
                }
                return HUDCommand(
                    key: cmd.trigger, label: cmd.label, type: cmd.type, value: cmd.value,
                    iconPath: AppCatalog.appURL(for: cmd.value)?.path)
            }
        }
    }

    /// The value a global key stores for an edited entry: for Open app, the picked app's path when its name alone
    /// would open another app or none (or when the key already stored that path), else the name.
    private func globalValue(_ entry: HUDCommand, old: String?) -> String {
        guard entry.actionType == .app, let path = entry.iconPath, AppCatalog.classify(path) == .app else {
            return entry.value
        }
        let oldPath = old.map { NSString(string: $0.trimmingCharacters(in: .whitespaces)).expandingTildeInPath }
        if oldPath == path || AppCatalog.appURL(for: entry.value)?.path != path { return path }
        return entry.value
    }

    /// "Foo" for /Applications/Foo.app.
    static func appName(_ path: String) -> String {
        URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
    }

    func set(_ kind: Kind, at index: Int, _ entry: HUDCommand) {
        switch kind {
        case .hud:
            guard items.indices.contains(index) else { return }
            items[index] = entry
        case .global:
            guard globalCommands.indices.contains(index) else { return }
            globalCommands[index] = GlobalKey(
                trigger: entry.key, label: entry.label, type: entry.type,
                value: globalValue(entry, old: globalCommands[index].value))
        }
    }

    func append(_ kind: Kind, _ entry: HUDCommand) {
        switch kind {
        case .hud: items.append(entry)
        case .global:
            globalCommands.append(
                GlobalKey(
                    trigger: entry.key, label: entry.label, type: entry.type, value: globalValue(entry, old: nil)))
        }
    }

    func remove(_ kind: Kind, at index: Int) {
        switch kind {
        case .hud: if items.indices.contains(index) { items.remove(at: index) }
        case .global: if globalCommands.indices.contains(index) { globalCommands.remove(at: index) }
        }
    }

    /// Why the binding of `owner` in the draft would not be armed, by the same rules the app arms the saved config
    /// with; nil when it would be.
    func notArmedReason(_ owner: BindingRules.Problem.Owner) -> String? {
        BindingRules.arm(triggers: global.triggers, globalCommands: globalCommands, items: items).problems
            .first { $0.owner == owner }?.reason
    }

    // MARK: - Conflicts
    enum Owner: Equatable { case trigger(Int), globalCommand(Int) }

    /// Another HUD trigger or global key bound to `hotkey`, and how to free it. The release runs later (the user
    /// clicks Use anyway after the field already took the hotkey), so it finds the entry again by its hotkey,
    /// skipping `except`, rather than trusting a position the list may no longer have.
    func triggerConflict(_ hotkey: Hotkey, except: Owner) -> (owner: String, release: () -> Void)? {
        for (i, text) in global.triggers.enumerated() where except != .trigger(i) && Hotkey(text) == hotkey {
            return (
                "HUD trigger \(i + 1)",
                { [weak self] in
                    guard let self = self else { return }
                    let keys = self.global.triggers
                    guard let at = SettingsModel.refind(hotkey, in: keys, near: i, skip: { except == .trigger($0) })
                    else { return }
                    self.global.triggers.remove(at: at)
                    self.onOtherSectionsChanged?()
                }
            )
        }
        for (i, cmd) in globalCommands.enumerated() where except != .globalCommand(i) && Hotkey(cmd.trigger) == hotkey {
            return (
                "global key «\(cmd.label)»",
                { [weak self] in
                    guard let self = self else { return }
                    let keys = self.globalCommands.map(\.trigger)
                    guard
                        let at = SettingsModel.refind(hotkey, in: keys, near: i, skip: { except == .globalCommand($0) })
                    else { return }
                    self.globalCommands[at].trigger = ""
                    self.onOtherSectionsChanged?()
                }
            )
        }
        return nil
    }

    /// Another HUD command bound to `hotkey`, and how to free it (found again at release, like triggerConflict).
    func itemConflict(_ hotkey: Hotkey, except index: Int) -> (owner: String, release: () -> Void)? {
        for (i, item) in items.enumerated() where i != index && Hotkey(item.key) == hotkey {
            return (
                "HUD command «\(item.label)»",
                { [weak self] in
                    guard let self = self else { return }
                    let keys = self.items.map(\.key)
                    guard let at = SettingsModel.refind(hotkey, in: keys, near: i, skip: { $0 == index }) else {
                        return
                    }
                    self.items[at].key = ""
                    self.onOtherSectionsChanged?()
                }
            )
        }
        return nil
    }

    /// Where an entry bound to `hotkey` is now: at `near` (where it was found) if it is still there, else the first
    /// other one; never a position `skip` names (the entry taking the hotkey). Nil when none is left.
    static func refind(_ hotkey: Hotkey, in keys: [String], near: Int, skip: (Int) -> Bool) -> Int? {
        let bound = keys.indices.filter { !skip($0) && Hotkey(keys[$0]) == hotkey }
        return bound.contains(near) ? near : bound.first
    }
}
