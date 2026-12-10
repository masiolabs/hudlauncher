import Cocoa

// MARK: - Key codes (ANSI, layout-independent)
/// macOS virtual key codes and the key names the config uses for them, lone modifiers and media keys.
enum KeyCodes {
    static let nameByCode: [Int64: String] = [
        0: "a", 1: "s", 2: "d", 3: "f", 4: "h", 5: "g", 6: "z", 7: "x", 8: "c", 9: "v",
        11: "b", 12: "q", 13: "w", 14: "e", 15: "r", 16: "y", 17: "t",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7",
        27: "-", 28: "8", 29: "0", 30: "]", 31: "o", 32: "u", 33: "[", 34: "i", 35: "p",
        36: "return", 37: "l", 38: "j", 39: "'", 40: "k", 41: ";", 42: "\\", 43: ",",
        44: "/", 45: "n", 46: "m", 47: ".", 48: "tab", 49: "space", 50: "`",
        51: "backspace", 53: "esc",
        96: "f5", 97: "f6", 98: "f7", 99: "f3", 100: "f8", 101: "f9", 103: "f11",
        105: "f13", 106: "f16", 107: "f14", 109: "f10", 111: "f12", 113: "f15",
        64: "f17", 79: "f18", 80: "f19", 90: "f20",
        115: "home", 116: "pageup", 117: "delete", 118: "f4", 119: "end", 120: "f2",
        121: "pagedown", 122: "f1", 123: "left", 124: "right", 125: "down", 126: "up",
        10: "section", 114: "help", 72: "volumeup", 73: "volumedown", 74: "mute",
        // Keypad: named so that a keypad digit is never taken for a key "the app has no name for".
        65: "kp.", 67: "kp*", 69: "kp+", 71: "kpclear", 75: "kp/", 76: "kpenter", 78: "kp-", 81: "kp=",
        82: "kp0", 83: "kp1", 84: "kp2", 85: "kp3", 86: "kp4", 87: "kp5", 88: "kp6", 89: "kp7",
        91: "kp8", 92: "kp9",
    ]

    /// Lone modifiers: key code -> (name, device-dependent side bit of the event flags, NX_DEVICE*KEYMASK).
    /// The side bits were verified with a real keyboard.
    static let loneByCode: [Int64: (name: String, bit: UInt64)] = [
        59: ("lctrl", 0x01), 56: ("lshift", 0x02), 60: ("rshift", 0x04), 55: ("lcmd", 0x08),
        54: ("rcmd", 0x10), 58: ("lopt", 0x20), 61: ("ropt", 0x40), 62: ("rctrl", 0x2000),
    ]
    static let loneNames: Set<String> = Set(loneByCode.values.map { $0.name })
    /// The Fn flag of the event flags (NX_SECONDARYFNMASK).
    static let fnBit: UInt64 = 0x80_0000
    /// Every side bit of a held modifier, Fn included: a lone modifier pressed while another is held is not alone.
    static let heldModifierBits: UInt64 = loneByCode.values.reduce(fnBit) { $0 | $1.bit }

    static let codeByName: [String: Int64] = {
        var map: [String: Int64] = [:]
        for (code, name) in nameByCode { map[name] = code }
        return map
    }()

    static let keyAliases: [String: String] = [
        "enter": "return", "escape": "esc", "forwarddelete": "delete",
        "pgup": "pageup", "pgdn": "pagedown", "pgdown": "pagedown",
    ]

    /// Keys for which macOS sets the fn flag implicitly; fn is ignored for them.
    static let fnImplicitKeys: Set<String> = {
        var keys: Set<String> = ["left", "right", "up", "down", "home", "end", "pageup", "pagedown", "delete"]
        for i in 1...20 { keys.insert("f\(i)") }
        return keys
    }()

    /// Media keys a Press keys action can press, by name -> NX_KEYTYPE_* (posted as system-defined events, never
    /// matched as triggers). Three of them also have keyboard key codes above (72-74), used only for recording.
    static let mediaKeys: [String: Int32] = [
        "volumeup": 0, "volumedown": 1, "brightnessup": 2, "brightnessdown": 3, "mute": 7,
        "playpause": 16, "nexttrack": 17, "prevtrack": 18,
    ]
    static func isMediaKey(_ name: String) -> Bool { mediaKeys[name] != nil }

    static func name(for code: Int64) -> String? { nameByCode[code] }
    /// The key's name, or `key<N>` for a code this table has no name for (a custom keyboard's own key).
    static func nameOrCode(for code: Int64) -> String { nameByCode[code] ?? "key\(code)" }
    static func code(for name: String) -> Int64? {
        if let code = codeByName[keyAliases[name] ?? name] { return code }
        return unnamedCode(name)
    }
    /// `key114` -> 114, only for codes this table has no name for.
    static func unnamedCode(_ name: String) -> Int64? {
        guard name.hasPrefix("key"), let code = Int64(name.dropFirst(3)), (0...127).contains(code),
            nameByCode[code] == nil, loneByCode[code] == nil,
            code != 57, code != 63
        else { return nil }  // Caps Lock, Fn: modifiers, never keys
        return code
    }
    static func isFunctionKey(_ name: String) -> Bool {
        guard name.hasPrefix("f"), let n = Int(name.dropFirst()) else { return false }
        return (1...20).contains(n)
    }
    /// The mouse button number of `btnN`.
    static func mouseButton(_ name: String) -> Int? {
        guard name.hasPrefix("btn"), let n = Int(name.dropFirst(3)), n >= 1 else { return nil }
        return n
    }
    /// A name the app knows: a named key, `key<N>`, `btn<N>`, a lone modifier or a media key.
    static func isKnownKey(_ name: String) -> Bool {
        code(for: name) != nil || mouseButton(name) != nil || loneNames.contains(name) || isMediaKey(name)
    }

    private static let displayNames: [String: String] = [
        "space": "Space", "return": "Return", "tab": "Tab", "esc": "Esc", "backspace": "⌫", "delete": "⌦",
        "left": "←", "right": "→", "up": "↑", "down": "↓", "home": "Home", "end": "End",
        "pageup": "PgUp", "pagedown": "PgDn", "help": "Help", "section": "§", "volumeup": "Volume Up",
        "volumedown": "Volume Down", "mute": "Mute", "brightnessup": "Brightness Up",
        "brightnessdown": "Brightness Down", "playpause": "Play/Pause", "nexttrack": "Next Track",
        "prevtrack": "Previous Track", "kpenter": "Keypad Enter", "kpclear": "Keypad Clear",
        "rcmd": "Right ⌘", "lcmd": "Left ⌘", "ropt": "Right ⌥", "lopt": "Left ⌥",
        "rctrl": "Right ⌃", "lctrl": "Left ⌃", "rshift": "Right ⇧", "lshift": "Left ⇧",
    ]
    /// What Settings shows for a key name: `K`, `F5`, `Space`, `Mouse button 4`, `Right ⌘`, `Key 114`.
    static func displayName(_ name: String) -> String {
        if let shown = displayNames[name] { return shown }
        if let button = mouseButton(name) { return "Mouse button \(button)" }
        if let code = unnamedCode(name) { return "Key \(code)" }
        if name.hasPrefix("kp") { return "Keypad " + name.dropFirst(2) }
        return name.uppercased()
    }
}
