import Testing
@testable import HUDLauncherCore

/// One way to write a key: symbols on the cap, words in parentheses after it in running text.
@Suite("Key cap text")
struct KeyCapTests {
    @Test("caps use symbols in Apple's modifier order, letters upper case, short named keys")
    func capTextUsesSymbols() {
        #expect(KeyCap.text("left") == "←")
        #expect(KeyCap.text("shift+f") == "⇧F")
        #expect(KeyCap.text("cmd+shift+4") == "⇧⌘4")
        #expect(KeyCap.text("s") == "S")
        #expect(KeyCap.text("opt+s") == "⌥S")
        #expect(KeyCap.text("ctrl+opt+f19") == "⌃⌥F19")
        #expect(KeyCap.text("esc") == "esc")
        #expect(KeyCap.text("btn4") == "Mouse 4")
        #expect(KeyCap.text("cmd+space") == "⌘Space")
        #expect(KeyCap.text(",") == ",")
        #expect(KeyCap.text("rcmd") == "Right ⌘")
    }

    @Test("running text: the cap, then the words in parentheses; a lone key has no words")
    func phrase() {
        #expect(KeyCap.phrase("opt+s") == "⌥S (opt+S)")
        #expect(KeyCap.phrase("cmd+shift+4") == "⇧⌘4 (shift+cmd+4)")
        #expect(KeyCap.phrase("f") == "F")
        #expect(KeyCap.words("left") == nil)
        #expect(KeyCap.words("ctrl+opt+f19") == "ctrl+opt+f19")
    }
}
