import Cocoa
import Carbon

// MARK: - Hotkey (normalized "mod+mod+key" representation)
/// A binding as written in the config: a set of modifier names and one key name ("cmd+shift+k", "btn5").
struct Hotkey: Hashable {
    /// A modifier: its name in hotkey text, the symbol Settings shows, and its flag in each API.
    struct Modifier {
        let name: String
        let symbol: String
        let cgFlag: CGEventFlags
        let nsFlag: NSEvent.ModifierFlags
        /// 0 for fn: Carbon cannot register it.
        let carbonMask: UInt32
    }

    /// Every modifier, in display order.
    static let modifierTable: [Modifier] = [
        Modifier(name: "ctrl", symbol: "⌃", cgFlag: .maskControl, nsFlag: .control, carbonMask: UInt32(controlKey)),
        Modifier(name: "opt", symbol: "⌥", cgFlag: .maskAlternate, nsFlag: .option, carbonMask: UInt32(optionKey)),
        Modifier(name: "shift", symbol: "⇧", cgFlag: .maskShift, nsFlag: .shift, carbonMask: UInt32(shiftKey)),
        Modifier(name: "cmd", symbol: "⌘", cgFlag: .maskCommand, nsFlag: .command, carbonMask: UInt32(cmdKey)),
        Modifier(name: "fn", symbol: "fn", cgFlag: .maskSecondaryFn, nsFlag: .function, carbonMask: 0),
    ]
    static let modifierOrder = modifierTable.map { $0.name }
    static let modifierAliases: [String: String] = [
        "ctrl": "ctrl", "control": "ctrl", "ctl": "ctrl",
        "opt": "opt", "option": "opt", "alt": "opt",
        "shift": "shift",
        "cmd": "cmd", "command": "cmd",
        "fn": "fn", "function": "fn", "globe": "fn",
    ]

    let modifiers: Set<String>
    let key: String

    var string: String { (Hotkey.modifierOrder.filter(modifiers.contains) + [key]).joined(separator: "+") }
    var isMouse: Bool { key.hasPrefix("btn") }
    /// The held modifiers, in display order.
    var orderedModifiers: [Modifier] { Hotkey.modifierTable.filter { modifiers.contains($0.name) } }

    init(modifiers: Set<String>, key: String) {
        self.key = key
        self.modifiers = KeyCodes.fnImplicitKeys.contains(key) ? modifiers.subtracting(["fn"]) : modifiers
    }

    /// Parses strings like "opt+s", "cmd+shift+k", "shift+cmd+ctrl+4", "btn5" in any modifier order.
    init?(_ string: String) {
        var mods: Set<String> = []
        var key: String?
        for raw in string.lowercased().split(separator: "+") {
            let token = raw.trimmingCharacters(in: .whitespaces)
            if token.isEmpty { continue }
            if let mod = Hotkey.modifierAliases[token] { mods.insert(mod); continue }
            if key != nil { return nil }
            key = KeyCodes.keyAliases[token] ?? token
        }
        guard let k = key else { return nil }
        self.init(modifiers: mods, key: k)
    }

    init(key: String, flags: CGEventFlags) {
        self.init(modifiers: Set(Hotkey.modifierTable.filter { flags.contains($0.cgFlag) }.map { $0.name }), key: key)
    }

    init(key: String, flags: NSEvent.ModifierFlags) {
        self.init(modifiers: Set(Hotkey.modifierTable.filter { flags.contains($0.nsFlag) }.map { $0.name }), key: key)
    }

    /// Keyboard NSEvent -> Hotkey (by physical key code). Nil for unknown keys.
    init?(keyEvent event: NSEvent) {
        guard let name = KeyCodes.name(for: Int64(event.keyCode)) else { return nil }
        self.init(key: name, flags: event.modifierFlags)
    }

    var cgFlags: CGEventFlags { CGEventFlags(orderedModifiers.map { $0.cgFlag }) }

    /// What Settings shows: `⌃ ⌥ K`, `Mouse button 5`, `Right ⌘`, `Key 114`.
    var display: String {
        (orderedModifiers.map { $0.symbol } + [KeyCodes.displayName(key)]).joined(separator: " ")
    }
}
