import Foundation

// MARK: - Key cap text
/// How a binding is written on a key cap and in running text. One rule for the HUD, Settings, Welcome and Help:
/// symbols on the cap (`⇧⌘4`, `←`, `Mouse 4`), the words in parentheses after it in running text (`⌥S (opt+S)`).
enum KeyCap {
    /// The cap's text: modifier symbols in Apple's order (⌃ ⌥ ⇧ ⌘), then the key; letters upper case; named keys
    /// short (`esc`, `Space`, `Mouse 4`). Text that is not a binding is shown as written, upper-cased.
    static func text(_ binding: String) -> String {
        guard let hotkey = Hotkey(binding) else { return binding.trimmingCharacters(in: .whitespaces).uppercased() }
        let mods = hotkey.orderedModifiers.map { $0.symbol.count > 1 ? $0.symbol + " " : $0.symbol }.joined()
        return mods + keyName(hotkey.key)
    }

    /// The words that follow a cap in running text: `opt+S`, `shift+cmd+4`; nil for a key without modifiers
    /// (a single key needs no words).
    static func words(_ binding: String) -> String? {
        guard let hotkey = Hotkey(binding), !hotkey.modifiers.isEmpty else { return nil }
        let key = hotkey.key.count == 1 ? hotkey.key.uppercased() : hotkey.key
        return (hotkey.orderedModifiers.map { $0.name } + [key]).joined(separator: "+")
    }

    /// The cap and its words for running text: `⌥S (opt+S)`, `F`.
    static func phrase(_ binding: String) -> String {
        words(binding).map { "\(text(binding)) (\($0))" } ?? text(binding)
    }

    private static func keyName(_ key: String) -> String {
        if key == "esc" { return "esc" }
        if let button = KeyCodes.mouseButton(key) { return "Mouse \(button)" }
        return KeyCodes.displayName(key)
    }
}
