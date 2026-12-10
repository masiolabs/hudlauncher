import Foundation

// MARK: - Config model
// Decoders are lenient: missing keys fall back to defaults instead of failing the whole config, and an entry or a
// colour that cannot be read is skipped or replaced and reported in `ConfigRoot.problems`.
struct Theme: Codable, Equatable {
    var background: String
    var accent: String
    var keyCap: String
    var text: String

    /// Human names of the colours that were present in the file but not a colour ("Background", "Labels", ...);
    /// each took the default theme's colour. Not encoded.
    var invalidColors: [String] = []
    /// Human name -> the unreadable value as found in the file (for the problem text). Not encoded.
    var invalidColorValues: [String: String] = [:]

    /// The product's own theme and the default: studio ink and paper, one green for keys.
    static let ink = Theme(background: "#1c1a2b", accent: "#9a98b5", keyCap: "#9be7b0", text: "#ececf2")
    /// Catppuccin Mocha, the default before Ink.
    static let mocha = Theme(background: "#1e1e2e", accent: "#cba6f7", keyCap: "#a6e3a1", text: "#cdd6f4")
    /// What a config without a theme gets, and what an unreadable colour falls back to.
    static let defaultTheme = ink

    /// The four colours with the names Settings shows, in display order.
    static let colorNames: [(key: WritableKeyPath<Theme, String>, name: String)] = [
        (\Theme.background, "Background"), (\Theme.keyCap, "Keys"), (\Theme.text, "Text"), (\Theme.accent, "Labels"),
    ]

    /// `#RRGGBB` or `RRGGBB`, any case, surrounding whitespace ignored.
    static func isValidHex(_ s: String) -> Bool {
        var hex = Substring(s.trimmingCharacters(in: .whitespacesAndNewlines))
        if hex.hasPrefix("#") { hex = hex.dropFirst() }
        return hex.count == 6 && hex.allSatisfy { $0.isHexDigit && $0.isASCII }
    }

    init(background: String, accent: String, keyCap: String, text: String) {
        self.background = background; self.accent = accent; self.keyCap = keyCap; self.text = text
    }

    private enum CodingKeys: String, CodingKey { case background = "base", accent = "mauve", keyCap = "green", text }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Theme.defaultTheme
        var invalid: [String] = []
        var values: [String: String] = [:]
        func color(_ key: CodingKeys, _ name: String, _ fallback: String) -> String {
            guard c.contains(key), (try? c.decodeNil(forKey: key)) == false else { return fallback }
            if let s = try? c.decode(String.self, forKey: key), Theme.isValidHex(s) { return s }
            invalid.append(name)
            values[name] = Theme.describe(c, key)
            return fallback
        }
        background = color(.background, "Background", d.background)
        accent = color(.accent, "Labels", d.accent)
        keyCap = color(.keyCap, "Keys", d.keyCap)
        text = color(.text, "Text", d.text)
        invalidColors = invalid
        invalidColorValues = values
    }

    private static func describe(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> String {
        if let s = try? c.decode(String.self, forKey: key) { return "\"\(s)\"" }
        if let b = try? c.decode(Bool.self, forKey: key) { return String(b) }
        if let i = try? c.decode(Int.self, forKey: key) { return String(i) }
        if let n = try? c.decode(Double.self, forKey: key) { return String(n) }
        return "not text"
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(background, forKey: .background)
        try c.encode(accent, forKey: .accent)
        try c.encode(keyCap, forKey: .keyCap)
        try c.encode(text, forKey: .text)
    }

    /// Equal when the four colours are equal as written; `invalidColors` is read-time bookkeeping and ignored.
    static func == (a: Theme, b: Theme) -> Bool {
        a.background == b.background && a.accent == b.accent && a.keyCap == b.keyCap && a.text == b.text
    }
}

struct GlobalConfig: Codable, Equatable {
    /// HUD triggers, keys and mouse buttons alike (at most BindingRules.maxTriggers are armed).
    var triggers: [String] = ["opt+s"]
    var theme: Theme = Theme.defaultTheme

    init() {}

    /// `settingsAppearance` (the Settings window's own look, removed with the redesign) is not read: an old value
    /// is ignored and no longer written.
    private enum CodingKeys: String, CodingKey { case triggers, theme, triggerKey, mouseTrigger }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let list = try c.decodeIfPresent([String].self, forKey: .triggers) {
            triggers = list
        } else {
            // Legacy configs: one keyboard trigger (`triggerKey`) and one mouse trigger (`mouseTrigger`) instead of
            // the `triggers` list.
            let key = try c.decodeIfPresent(String.self, forKey: .triggerKey) ?? "opt+s"
            let mouse = try c.decodeIfPresent(String.self, forKey: .mouseTrigger)
            triggers = [key] + (mouse.map { [$0] } ?? [])
        }
        theme = try c.decodeIfPresent(Theme.self, forKey: .theme) ?? Theme.defaultTheme
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(triggers, forKey: .triggers)
        try c.encode(theme, forKey: .theme)
    }
}

struct GlobalKey: Codable, Equatable {
    var trigger: String
    var label: String
    var type: String
    var value: String

    /// The known action type of `type`; nil for an unknown one.
    var actionType: ActionType? { ActionType(rawValue: type) }
}

struct ConfigRoot: Codable {
    var global: GlobalConfig = GlobalConfig()
    var items: [HUDCommand] = []
    var globalCommands: [GlobalKey]?
    /// What could not be read, as English lines for Settings ("HUD command 2 could not be read"). Not encoded.
    var problems: [String] = []

    init(global: GlobalConfig, items: [HUDCommand], globalCommands: [GlobalKey]?) {
        self.global = global; self.items = items; self.globalCommands = globalCommands
    }

    private enum CodingKeys: String, CodingKey { case global, items, globalCommands }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        var problems: [String] = []
        do {
            global = try c.decodeIfPresent(GlobalConfig.self, forKey: .global) ?? GlobalConfig()
        } catch {
            global = GlobalConfig()
            problems.append("The global section could not be read")
        }
        for name in global.theme.invalidColors {
            let value = global.theme.invalidColorValues[name].map { " (\($0))" } ?? ""
            problems.append("Theme colour \(name) is not a colour\(value)")
        }
        items =
            ConfigRoot.decodeEntries(
                c, .items, entryName: "HUD command", listName: "HUD commands",
                problems: &problems) ?? []
        globalCommands = ConfigRoot.decodeEntries(
            c, .globalCommands, entryName: "Global key", listName: "Global keys",
            problems: &problems)
        self.problems = problems
    }

    /// Decodes a list entry by entry; an entry that fails is skipped and reported (1-based index in the file).
    /// Nil when the key is absent or null; a value that is not a list counts as one problem and gives [].
    private static func decodeEntries<T: Decodable>(
        _ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys,
        entryName: String, listName: String,
        problems: inout [String]
    ) -> [T]? {
        guard c.contains(key), (try? c.decodeNil(forKey: key)) == false else { return nil }
        guard var list = try? c.nestedUnkeyedContainer(forKey: key) else {
            problems.append("The \(listName) could not be read")
            return []
        }
        var result: [T] = []
        var index = 0
        while !list.isAtEnd {
            index += 1
            if let entry = try? list.decode(T.self) {
                result.append(entry)
            } else {
                problems.append("\(entryName) \(index) could not be read")
                // A failed decode does not advance the container; skip the entry explicitly.
                if (try? list.decode(Skip.self)) == nil { break }
            }
        }
        return result
    }

    /// Decodes any JSON value (null included) and throws it away.
    private struct Skip: Decodable { init(from decoder: Decoder) throws {} }
}

struct HUDCommand: Codable, Equatable {
    var key: String
    var label: String
    var type: String  // an ActionType raw value; any other string is kept as is
    var value: String
    var iconPath: String?

    /// The known action type of `type`; nil for an unknown one.
    var actionType: ActionType? { ActionType(rawValue: type) }

    /// The path whose icon the entry shows: `iconPath`, else for an Open app entry the app its value resolves to.
    var resolvedAppPath: String? {
        iconPath ?? (actionType == .app ? AppCatalog.appURL(for: value)?.path : nil)
    }
}
