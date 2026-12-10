import Testing
@testable import HUDLauncherCore

@Suite("Theme presets")
struct ThemePresetTests {
    @Test("Mocha's colours select Mocha; one changed colour makes it Custom")
    func presetRecognized() {
        var theme = Theme(background: "#1e1e2e", accent: "#cba6f7", keyCap: "#a6e3a1", text: "#cdd6f4")
        #expect(ThemePresets.match(theme)?.name == "Mocha")
        theme.keyCap = "#00ff00"
        #expect(ThemePresets.match(theme) == nil)
    }

    @Test("six presets in order, all valid colours, Ink is the default theme")
    func presetList() {
        #expect(ThemePresets.all.map(\.name) == ["Ink", "Paper", "Mocha", "Latte", "Cyberpunk", "Retro"])
        for preset in ThemePresets.all {
            for (key, name) in Theme.colorNames {
                #expect(Theme.isValidHex(preset.theme[keyPath: key]), "\(preset.name) \(name)")
            }
            #expect(ThemePresets.match(preset.theme)?.name == preset.name)
        }
        #expect(ThemePresets.all[0].theme == Theme.defaultTheme)
        #expect(ThemePresets.all[2].theme == Theme.mocha)
        #expect(
            ThemePresets.all[5].theme
                == Theme(background: "#282828", accent: "#fe8019", keyCap: "#b8bb26", text: "#ebdbb2"))
    }

    @Test("every preset's keys and names are readable on its background (at least 4.5:1)")
    func keysAreReadable() {
        for preset in ThemePresets.all {
            let t = preset.theme
            #expect(ThemeColor.contrast(t.keyCap, t.background) >= 4.5, "\(preset.name) keys")
            #expect(ThemeColor.contrast(t.text, t.background) >= 4.5, "\(preset.name) text")
        }
        #expect(ThemeColor.isLight("#f3f3f6") && ThemeColor.isLight("#eff1f5"))
        #expect(!ThemeColor.isLight("#1c1a2b") && !ThemeColor.isLight("#282828"))
    }

    @Test("old Latte and Minimal colours are no preset any more: they show as Custom")
    func removedPresetsAreCustom() {
        let oldLatte = Theme(background: "#eff1f5", accent: "#8839ef", keyCap: "#40a02b", text: "#4c4f69")
        let minimal = Theme(background: "#18181b", accent: "#e4e4e7", keyCap: "#a1a1aa", text: "#fafafa")
        #expect(ThemePresets.match(oldLatte) == nil)
        #expect(ThemePresets.match(minimal) == nil)
    }

    @Test("matching ignores case and the #")
    func caseAndHash() {
        let latte = Theme(background: "EFF1F5", accent: "#8839EF", keyCap: "2F7A1F", text: " #4c4f69")
        #expect(ThemePresets.match(latte)?.name == "Latte")
    }
}
