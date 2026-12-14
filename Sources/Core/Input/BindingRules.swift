import Foundation

// MARK: - Binding rules
/// What may be bound, and why not.
/// One set of rules for the recorder in Settings and for loading the config.
enum BindingRules {
    /// Lone modifiers that may be a trigger on their own (fire on release).
    static let allowedLone: Set<String> = ["rcmd", "ropt"]
    static let maxTriggers = 5

    static let reasonPlainKey =
        "A key without ⌘, ⌥, ⌃ or ⇧ would be taken from every app. Add a modifier, or use F1–F20."
    static let reasonEsc = "Esc cancels recording and closes the HUD."
    static let reasonClick = "The left and right mouse buttons cannot be hotkeys."
    static let reasonLeftModifier = "A left modifier alone would fire on every ⌘C or ⌥-letter. Use right ⌘ or right ⌥."
    static let reasonLoneWithModifiers = "Right ⌘ or right ⌥ works alone, without other modifiers."
    static let reasonItemTrigger = "This is a HUD trigger: inside the HUD it closes the HUD."
    static let reasonItemEsc = "Esc closes the HUD."
    static let reasonItemLone = "A lone modifier can only be a trigger."
    static let reasonMediaKey = "Media keys cannot be listened for; they can only be pressed by Press keys."
    static let reasonPressMouse = "Press keys sends keys, not mouse buttons."
    static let reasonPressLone = "Press keys needs a key; a modifier alone cannot be pressed."

    /// Why an entry of a type this version does not know is not armed (the entry itself is kept in the file).
    static func reasonUnknownType(_ type: String) -> String {
        "Its type «\(type)» is not known to this version of HUD Launcher."
    }

    /// Why `hotkey` cannot be a HUD trigger or a global command, if it cannot.
    static func triggerRefusal(_ hotkey: Hotkey) -> String? {
        let key = hotkey.key
        if let reason = unknownOrClick(hotkey) { return reason }
        if KeyCodes.loneNames.contains(key) {
            if !allowedLone.contains(key) { return reasonLeftModifier }
            return hotkey.modifiers.isEmpty ? nil : reasonLoneWithModifiers
        }
        if !hotkey.modifiers.isEmpty { return nil }
        if KeyCodes.mouseButton(key) != nil || KeyCodes.isFunctionKey(key) || KeyCodes.unnamedCode(key) != nil {
            return nil
        }
        return key == "esc" ? reasonEsc : reasonPlainKey
    }

    /// Why `hotkey` cannot be a HUD item key, given the HUD triggers, if it cannot.
    static func itemKeyRefusal(_ hotkey: Hotkey, triggers: [Hotkey]) -> String? {
        if let reason = unknownOrClick(hotkey) { return reason }
        if KeyCodes.loneNames.contains(hotkey.key) { return reasonItemLone }
        if hotkey.key == "esc" && hotkey.modifiers.isEmpty { return reasonItemEsc }
        if triggers.contains(hotkey) { return reasonItemTrigger }
        return nil
    }

    /// Why `hotkey` cannot be recorded for a Press keys action, if it cannot: it posts keys, so mouse buttons and
    /// lone modifiers are refused; anything else (a lone letter, Esc, a media key) is fine.
    static func pressKeysRefusal(_ hotkey: Hotkey) -> String? {
        if KeyCodes.mouseButton(hotkey.key) != nil { return reasonPressMouse }
        if KeyCodes.loneNames.contains(hotkey.key) { return reasonPressLone }
        return KeyCodes.isKnownKey(hotkey.key) ? nil : "Unknown key «\(hotkey.key)»."
    }

    private static func unknownOrClick(_ hotkey: Hotkey) -> String? {
        if KeyCodes.isMediaKey(hotkey.key) { return reasonMediaKey }
        if let button = KeyCodes.mouseButton(hotkey.key) { return button <= 2 ? reasonClick : nil }
        return KeyCodes.isKnownKey(hotkey.key) ? nil : "Unknown key «\(hotkey.key)»."
    }

    // MARK: - Config check
    /// One binding of the config that will not be armed, and why.
    struct Problem: Equatable {
        enum Owner: Equatable { case trigger(Int), globalCommand(Int), hudItem(Int) }
        let owner: Owner
        let text: String
        let reason: String
    }

    /// The bindings a config arms, in order, and the problems of those it does not arm. Refused bindings, entries of
    /// an unknown type, triggers past the fifth and the later of two equal ones (triggers and global commands share
    /// one space; HUD items their own) are dropped. Settings marks "Not active" from these same problems.
    struct Armed {
        var triggers: [Hotkey] = []
        var globalCommands: [(Hotkey, GlobalKey)] = []
        var hudItems: [(Hotkey, HUDCommand)] = []
        var problems: [Problem] = []
    }

    static func arm(triggers: [String], globalCommands: [GlobalKey], items: [HUDCommand]) -> Armed {
        var armed = Armed()
        var owners: [Hotkey: String] = [:]
        func parse(_ text: String, _ owner: Problem.Owner) -> Hotkey? {
            // An empty key is an entry with nothing bound yet (new, or freed by "Use anyway"): not a problem.
            if text.trimmingCharacters(in: .whitespaces).isEmpty { return nil }
            guard let hotkey = Hotkey(text) else {
                armed.problems.append(Problem(owner: owner, text: text, reason: "Cannot read «\(text)»."))
                return nil
            }
            return hotkey
        }
        for (i, text) in triggers.enumerated() {
            guard let hotkey = parse(text, .trigger(i)) else { continue }
            if i >= maxTriggers {
                armed.problems.append(
                    Problem(owner: .trigger(i), text: text, reason: "At most \(maxTriggers) triggers."))
            } else if let reason = triggerRefusal(hotkey) {
                armed.problems.append(Problem(owner: .trigger(i), text: text, reason: reason))
            } else if let first = owners[hotkey] {
                armed.problems.append(Problem(owner: .trigger(i), text: text, reason: "Already used by \(first)."))
            } else {
                owners[hotkey] = "HUD trigger \(i + 1)"
                armed.triggers.append(hotkey)
            }
        }
        for (i, command) in globalCommands.enumerated() {
            guard let hotkey = parse(command.trigger, .globalCommand(i)) else { continue }
            if command.actionType == nil {
                armed.problems.append(
                    Problem(owner: .globalCommand(i), text: command.trigger, reason: reasonUnknownType(command.type)))
            } else if let reason = triggerRefusal(hotkey) {
                armed.problems.append(Problem(owner: .globalCommand(i), text: command.trigger, reason: reason))
            } else if let first = owners[hotkey] {
                armed.problems.append(
                    Problem(owner: .globalCommand(i), text: command.trigger, reason: "Already used by \(first)."))
            } else {
                owners[hotkey] = "global key «\(command.label)»"
                armed.globalCommands.append((hotkey, command))
            }
        }
        var itemOwners: [Hotkey: String] = [:]
        for (i, item) in items.enumerated() {
            guard let hotkey = parse(item.key, .hudItem(i)) else { continue }
            if item.actionType == nil {
                armed.problems.append(Problem(owner: .hudItem(i), text: item.key, reason: reasonUnknownType(item.type)))
            } else if let reason = itemKeyRefusal(hotkey, triggers: armed.triggers) {
                armed.problems.append(Problem(owner: .hudItem(i), text: item.key, reason: reason))
            } else if let first = itemOwners[hotkey] {
                armed.problems.append(Problem(owner: .hudItem(i), text: item.key, reason: "Already used by \(first)."))
            } else {
                itemOwners[hotkey] = "HUD command «\(item.label)»"
                armed.hudItems.append((hotkey, item))
            }
        }
        return armed
    }
}
