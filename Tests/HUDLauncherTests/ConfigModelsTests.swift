import Foundation
import Testing
@testable import HUDLauncherCore

/// Decoding is tested on in-memory JSON only; nothing here touches ~/.hudlauncher.json.
@Suite("ConfigModels lenient decoding")
struct ConfigModelsTests {
    private func decode(_ json: String) throws -> ConfigRoot {
        try JSONDecoder().decode(ConfigRoot.self, from: Data(json.utf8))
    }

    private func expectDefaultTheme(_ t: Theme) {
        let d = Theme.defaultTheme
        #expect(t.background == d.background && t.accent == d.accent && t.keyCap == d.keyCap && t.text == d.text)
    }

    @Test("empty object gives all defaults")
    func emptyObject() throws {
        let root = try decode("{}")
        #expect(root.global.triggers == ["opt+s"])
        expectDefaultTheme(root.global.theme)
        #expect(root.items.isEmpty)
        #expect(root.globalCommands == nil)
    }

    @Test("the default theme is Ink")
    func defaultThemeValues() {
        let d = Theme.defaultTheme
        #expect(d == Theme.ink)
        #expect(d.background == "#1c1a2b")
        #expect(d.accent == "#9a98b5")
        #expect(d.keyCap == "#9be7b0")
        #expect(d.text == "#ececf2")
    }

    @Test("a config without a theme gets Ink")
    func missingThemeIsInk() throws {
        #expect(try decode(#"{"global": {"triggers": ["opt+s"]}}"#).global.theme == Theme.ink)
        #expect(try decode("{}").global.theme == Theme.ink)
    }

    @Test("empty global and empty theme give defaults")
    func emptyNested() throws {
        let root = try decode(#"{"global": {"theme": {}}}"#)
        #expect(root.global.triggers == ["opt+s"])
        expectDefaultTheme(root.global.theme)
    }

    @Test("null values count as missing")
    func nullsAreMissing() throws {
        let root = try decode(#"{"global": null, "items": null, "globalCommands": null}"#)
        #expect(root.global.triggers == ["opt+s"])
        #expect(root.items.isEmpty)
        #expect(root.globalCommands == nil)
        let theme = try decode(##"{"global": {"theme": {"base": null, "mauve": "#000000"}}}"##).global.theme
        #expect(theme.background == Theme.defaultTheme.background)
        #expect(theme.accent == "#000000")
    }

    @Test("missing theme keys fall back to default colours one by one")
    func partialTheme() throws {
        let theme = try decode(##"{"global": {"theme": {"base": "#111111", "text": "#222222"}}}"##).global.theme
        #expect(theme.background == "#111111")
        #expect(theme.text == "#222222")
        #expect(theme.accent == Theme.defaultTheme.accent)
        #expect(theme.keyCap == Theme.defaultTheme.keyCap)
    }

    @Test("old triggerKey + mouseTrigger migrate to the triggers list, keyboard first")
    func legacyTriggersMigrate() throws {
        let g = try decode(#"{"global": {"triggerKey": "cmd+shift+k", "mouseTrigger": "btn5"}}"#).global
        #expect(g.triggers == ["cmd+shift+k", "btn5"])
        expectDefaultTheme(g.theme)
        #expect(try decode(#"{"global": {"triggerKey": "f20"}}"#).global.triggers == ["f20"])
    }

    @Test("a triggers list wins over the old keys and round-trips without them")
    func triggersList() throws {
        let g = try decode(#"{"global": {"triggers": ["opt+s", "btn4", "rcmd"], "triggerKey": "f1"}}"#).global
        #expect(g.triggers == ["opt+s", "btn4", "rcmd"])
        let text = String(decoding: try JSONEncoder().encode(g), as: UTF8.self)
        #expect(text.contains("triggers") && !text.contains("triggerKey") && !text.contains("mouseTrigger"))
        #expect(try decode(#"{"global": {"triggers": []}}"#).global.triggers.isEmpty)
    }

    @Test("items and globalCommands present")
    func itemsAndCommandsPresent() throws {
        let root = try decode(
            """
            {
              "items": [
                {"key": "t", "label": "Terminal", "type": "app", "value": "/System/Applications/Utilities/Terminal.app"},
                {"key": "x", "label": "Echo", "type": "shell", "value": "echo hi", "iconPath": "/tmp/i.png"}
              ],
              "globalCommands": [
                {"trigger": "btn4", "label": "Back", "type": "keys", "value": "cmd+["}
              ]
            }
            """)
        #expect(root.items.count == 2)
        #expect(
            root.items[0]
                == HUDCommand(
                    key: "t", label: "Terminal", type: "app",
                    value: "/System/Applications/Utilities/Terminal.app", iconPath: nil))
        #expect(root.items[1].iconPath == "/tmp/i.png")
        #expect(root.globalCommands?.count == 1)
        #expect(root.globalCommands?[0].trigger == "btn4")
        #expect(root.globalCommands?[0].value == "cmd+[")
    }

    @Test("empty arrays stay empty (globalCommands is [] not nil)")
    func emptyArrays() throws {
        let root = try decode(#"{"items": [], "globalCommands": []}"#)
        #expect(root.items.isEmpty)
        #expect(root.globalCommands?.isEmpty == true)
    }

    @Test("unknown keys are ignored")
    func unknownKeys() throws {
        let root = try decode(
            #"{"version": 3, "global": {"foo": 1}, "items": [{"key": "a", "label": "A", "type": "app", "value": "v", "extra": true}]}"#
        )
        #expect(root.items.count == 1)
        #expect(root.global.triggers == ["opt+s"])
    }

    @Test("a HUD command that cannot be read is skipped, the others load, one problem is reported")
    func malformedItemIsSkipped() throws {
        // Second item: no value.
        let root = try decode(
            """
            {"items": [
              {"key": "a", "label": "A", "type": "app", "value": "v"},
              {"key": "b", "label": "B", "type": "app"},
              {"key": "c", "label": "C", "type": "shell", "value": "true"}
            ]}
            """)
        #expect(root.items.map(\.key) == ["a", "c"])
        #expect(root.problems == ["HUD command 2 could not be read"])
        // Second item: a number where text is expected.
        let typed = try decode(
            """
            {"items": [
              {"key": "a", "label": "A", "type": "app", "value": "v"},
              {"key": "b", "label": "B", "type": "app", "value": 5},
              {"key": "c", "label": "C", "type": "shell", "value": "true"}
            ]}
            """)
        #expect(typed.items.map(\.key) == ["a", "c"])
        #expect(typed.problems.count == 1)
    }

    @Test("a global key that is not an object is skipped, the other loads, one problem is reported")
    func malformedCommandIsSkipped() throws {
        let root = try decode(
            #"{"globalCommands": ["btn4", {"trigger": "btn5", "label": "Fwd", "type": "keys", "value": "cmd+]"}]}"#)
        #expect(root.globalCommands == [GlobalKey(trigger: "btn5", label: "Fwd", type: "keys", value: "cmd+]")])
        #expect(root.problems == ["Global key 1 could not be read"])
        let missing = try decode(#"{"globalCommands": [{"trigger": "btn4", "label": "Back"}]}"#)
        #expect(missing.globalCommands?.isEmpty == true)
        #expect(missing.problems == ["Global key 1 could not be read"])
    }

    @Test("null and non-object entries are skipped and counted, every entry after them still loads")
    func oddEntriesSkipped() throws {
        let root = try decode(
            """
            {"items": [null, 3, "x", [], {"key": "a", "label": "A", "type": "app", "value": "v"}, {}]}
            """)
        #expect(root.items.map(\.key) == ["a"])
        #expect(
            root.problems == (1...4).map { "HUD command \($0) could not be read" } + ["HUD command 6 could not be read"]
        )
    }

    @Test("a list that is not a list gives no entries and one problem")
    func listNotAList() throws {
        let root = try decode(#"{"items": {}, "globalCommands": "x"}"#)
        #expect(root.items.isEmpty)
        #expect(root.globalCommands?.isEmpty == true)
        #expect(root.problems.count == 2)
    }

    @Test("a global section that cannot be read falls back to defaults and is one problem")
    func badGlobalFallsBack() throws {
        for json in [
            #"{"global": 5}"#, #"{"global": {"triggerKey": 5}}"#, #"{"global": {"triggers": "opt+s"}}"#,
            #"{"global": {"theme": "dark"}}"#,
        ] {
            let root = try decode(json)
            #expect(root.global.triggers == ["opt+s"], "\(json)")
            expectDefaultTheme(root.global.theme)
            #expect(root.problems == ["The global section could not be read"], "\(json)")
        }
        // The rest of the file still loads.
        let root = try decode(#"{"global": [], "items": [{"key": "a", "label": "A", "type": "app", "value": "v"}]}"#)
        #expect(root.items.count == 1)
    }

    @Test("an invalid colour takes the default and the problem names it")
    func invalidColorFallsBack() throws {
        let root = try decode(##"{"global": {"theme": {"base": "#zzz", "mauve": "#123456"}}}"##)
        #expect(root.global.theme.background == Theme.defaultTheme.background)
        #expect(root.global.theme.accent == "#123456")
        #expect(root.global.theme.invalidColors == ["Background"])
        #expect(root.problems.count == 1)
        #expect(root.problems[0].contains("Background") && root.problems[0].contains("#zzz"))
        // A number, an empty string, a 3-digit colour: each named.
        let theme = try decode(##"{"global": {"theme": {"base": 1, "mauve": "", "green": "#fff", "text": "ABCDEF"}}}"##)
            .global.theme
        #expect(theme.invalidColors == ["Background", "Labels", "Keys"])
        #expect(
            theme
                == Theme(
                    background: Theme.defaultTheme.background, accent: Theme.defaultTheme.accent,
                    keyCap: Theme.defaultTheme.keyCap, text: "ABCDEF"))
        // Not written back.
        let text = String(decoding: try JSONEncoder().encode(theme), as: UTF8.self)
        #expect(!text.contains("invalid"))
    }

    @Test("isValidHex accepts #RRGGBB and RRGGBB in any case, trimmed")
    func validHex() {
        for s in ["#1e1e2e", "1E1E2E", " #ABCdef ", "000000"] { #expect(Theme.isValidHex(s), "\(s)") }
        for s in ["", "#", "#fff", "#1e1e2", "#1e1e2e0", "#gggggg", "##1e1e2e", "1e 1e2e", "#１２３４５６"] {
            #expect(!Theme.isValidHex(s), "\(s)")
        }
    }

    @Test("an old settingsAppearance is ignored without a problem and not written back")
    func settingsAppearanceIgnored() throws {
        for json in [
            #"{"global": {"settingsAppearance": "dark"}}"#, #"{"global": {"settingsAppearance": "neon"}}"#,
            #"{"global": {"settingsAppearance": 3}}"#,
        ] {
            let root = try decode(json)
            #expect(root.problems.isEmpty, "\(json)")
            let text = String(decoding: try JSONEncoder().encode(root), as: UTF8.self)
            #expect(!text.contains("settingsAppearance"), "\(json)")
        }
    }

    @Test("a clean config has no problems, and problems are not written back")
    func noProblems() throws {
        let root = try decode(
            #"{"items": [{"key": "a", "label": "A", "type": "app", "value": "v"}], "globalCommands": []}"#)
        #expect(root.problems.isEmpty)
        var bad = try decode(#"{"items": [{"key": "a"}]}"#)
        #expect(!bad.problems.isEmpty)
        bad.items = []
        let text = String(decoding: try JSONEncoder().encode(bad), as: UTF8.self)
        #expect(!text.contains("problems"))
    }

    @Test("theme equality compares the four colours only")
    func themeEquality() throws {
        let decoded = try decode(##"{"global": {"theme": {"base": "#zzz"}}}"##).global.theme
        #expect(decoded == Theme.defaultTheme)
        var other = Theme.defaultTheme
        other.text = "#000000"
        #expect(other != Theme.defaultTheme)
        #expect(Theme.colorNames.map(\.name) == ["Background", "Keys", "Text", "Labels"])
        #expect(Theme.mocha[keyPath: Theme.colorNames[3].key] == "#cba6f7")
    }

    @Test("not a JSON object throws")
    func notAnObject() {
        #expect(throws: (any Error).self) { try decode("[]") }
        #expect(throws: (any Error).self) { try decode("") }
    }

    @Test("encode then decode round-trips; nil optionals are omitted")
    func roundTrip() throws {
        var g = GlobalConfig()
        g.triggers = ["ctrl+space"]
        g.theme.keyCap = "#00ff00"
        let root = ConfigRoot(
            global: g,
            items: [HUDCommand(key: "a", label: "A", type: "shell", value: "true", iconPath: nil)],
            globalCommands: nil)
        let data = try JSONEncoder().encode(root)
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("globalCommands"))
        #expect(!text.contains("mouseTrigger"))
        #expect(!text.contains("iconPath"))
        let back = try JSONDecoder().decode(ConfigRoot.self, from: data)
        #expect(back.global.triggers == ["ctrl+space"])
        #expect(back.global.theme.keyCap == "#00ff00")
        #expect(back.global.theme.background == Theme.defaultTheme.background)
        #expect(back.items == root.items)
        #expect(back.globalCommands == nil)
    }
}
