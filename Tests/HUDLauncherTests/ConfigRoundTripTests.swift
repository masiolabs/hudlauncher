import Foundation
import Testing
@testable import HUDLauncherCore

/// JSON in -> model -> JSON out through ConfigStore, on files in a fresh temp directory (never the real config).
/// Pins the exact bytes the app writes today so a refactor of the models or the store cannot change the file format.
@Suite("Config round trip")
struct ConfigRoundTripTests {
    let dir: URL
    var url: URL { dir.appendingPathComponent("config.json") }
    var backup: URL { dir.appendingPathComponent("config.json.bak") }

    init() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cl-roundtrip-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    func write(_ text: String) throws { try Data(text.utf8).write(to: url) }
    func read() throws -> String { String(decoding: try Data(contentsOf: url), as: UTF8.self) }
    func store() -> ConfigStore { ConfigStore(url: url, backupURL: backup) }

    /// Loads `text` from disk, saves the model back, returns what was written.
    func loadAndSave(_ text: String) throws -> (root: ConfigRoot, problems: [String], written: String) {
        try write(text)
        let s = store()
        s.load()
        let root = s.root, problems = s.problems
        try s.save(root)
        return (root, problems, try read())
    }

    static let sample = ConfigRoot(
        global: {
            var g = GlobalConfig()
            g.triggers = ["opt+s", "btn5"]
            g.theme = Theme.mocha
            return g
        }(),
        items: [
            HUDCommand(key: "s", label: "Safari", type: "app", value: "Safari", iconPath: "/Applications/Safari.app"),
            HUDCommand(key: "e", label: "Echo", type: "shell", value: "echo \"hi\" | tr a-z A-Z", iconPath: nil),
        ],
        globalCommands: [GlobalKey(trigger: "btn4", label: "Back", type: "keys", value: "cmd+[")])

    /// What the app writes for `sample`: pretty-printed, sorted keys, ` : ` separators, slashes escaped, no newline
    /// at the end, nil iconPath omitted.
    static let sampleJSON = #"""
        {
          "global" : {
            "theme" : {
              "base" : "#1e1e2e",
              "green" : "#a6e3a1",
              "mauve" : "#cba6f7",
              "text" : "#cdd6f4"
            },
            "triggers" : [
              "opt+s",
              "btn5"
            ]
          },
          "globalCommands" : [
            {
              "label" : "Back",
              "trigger" : "btn4",
              "type" : "keys",
              "value" : "cmd+["
            }
          ],
          "items" : [
            {
              "iconPath" : "\/Applications\/Safari.app",
              "key" : "s",
              "label" : "Safari",
              "type" : "app",
              "value" : "Safari"
            },
            {
              "key" : "e",
              "label" : "Echo",
              "type" : "shell",
              "value" : "echo \"hi\" | tr a-z A-Z"
            }
          ]
        }
        """#

    @Test("a saved config is byte for byte the format the app has always written")
    func exactBytes() throws {
        try store().save(Self.sample)
        #expect(try read() == Self.sampleJSON)
    }

    @Test("the written file loads back to the same model with no problems, and saving it again changes nothing")
    func stable() throws {
        let (root, problems, written) = try loadAndSave(Self.sampleJSON)
        #expect(problems.isEmpty)
        #expect(written == Self.sampleJSON)
        #expect(root.global.triggers == Self.sample.global.triggers)
        #expect(root.global.theme == Self.sample.global.theme)
        #expect(root.items == Self.sample.items)
        #expect(root.globalCommands == Self.sample.globalCommands)
    }

    @Test("stored theme colours are kept as they are: a Mocha config stays Mocha after load and save")
    func storedThemeKept() throws {
        let (root, _, written) = try loadAndSave(Self.sampleJSON)
        #expect(root.global.theme == Theme.mocha)
        #expect(ThemePresets.match(root.global.theme)?.name == "Mocha")
        #expect(written.contains("\"base\" : \"#1e1e2e\""))
    }

    @Test(
        "hand-written compact JSON in any key order is rewritten in the app's format; an old settingsAppearance is dropped"
    )
    func compactInput() throws {
        let compact =
            ##"{"items":[{"value":"Safari","type":"app","label":"Safari","key":"s","iconPath":"/Applications/Safari.app"},{"label":"Echo","key":"e","type":"shell","value":"echo \"hi\" | tr a-z A-Z"}],"globalCommands":[{"value":"cmd+[","type":"keys","trigger":"btn4","label":"Back"}],"global":{"triggers":["opt+s","btn5"],"settingsAppearance":"dark","theme":{"text":"#cdd6f4","mauve":"#cba6f7","green":"#a6e3a1","base":"#1e1e2e"}}}"##
        #expect(try loadAndSave(compact).written == Self.sampleJSON)
    }

    @Test("legacy triggerKey and mouseTrigger are read, and saved back as a triggers list only")
    func legacyKeys() throws {
        let (root, problems, written) = try loadAndSave(
            #"""
            {"global": {"triggerKey": "ctrl+opt+f19", "mouseTrigger": "btn6"}, "items": []}
            """#)
        #expect(problems.isEmpty)
        #expect(root.global.triggers == ["ctrl+opt+f19", "btn6"])
        #expect(!written.contains("triggerKey") && !written.contains("mouseTrigger"))
        let reread = store()
        reread.load()
        #expect(reread.root.global.triggers == ["ctrl+opt+f19", "btn6"])
    }

    @Test("legacy triggerKey alone, and no trigger at all, both save the expected triggers list")
    func legacyKeyAlone() throws {
        #expect(try loadAndSave(#"{"global": {"triggerKey": "f20"}}"#).root.global.triggers == ["f20"])
        #expect(try loadAndSave(#"{"global": {}}"#).root.global.triggers == ["opt+s"])
    }

    @Test("an empty file object saves the full default config")
    func defaultsWritten() throws {
        let written = try loadAndSave("{}").written
        #expect(
            written == #"""
                {
                  "global" : {
                    "theme" : {
                      "base" : "#1c1a2b",
                      "green" : "#9be7b0",
                      "mauve" : "#9a98b5",
                      "text" : "#ececf2"
                    },
                    "triggers" : [
                      "opt+s"
                    ]
                  },
                  "items" : [

                  ]
                }
                """#)
    }

    @Test("absent globalCommands stays absent; an empty list is written as an empty list")
    func globalCommandsNilVersusEmpty() throws {
        #expect(!(try loadAndSave(#"{"items": []}"#).written.contains("globalCommands")))
        let empty = try loadAndSave(#"{"items": [], "globalCommands": []}"#)
        #expect(empty.root.globalCommands == [])
        #expect(empty.written.contains("\"globalCommands\" : [\n\n  ]"))
    }

    @Test("CURRENT BEHAVIOUR: keys the app does not know are dropped on save")
    func unknownKeysDropped() throws {
        let (root, problems, written) = try loadAndSave(
            #"""
            {"version": 2, "global": {"triggers": ["opt+s"], "extra": 1},
             "items": [{"key": "a", "label": "A", "type": "shell", "value": "true", "note": "x"}]}
            """#)
        #expect(problems.isEmpty)
        #expect(root.items.count == 1)
        #expect(!written.contains("version") && !written.contains("extra") && !written.contains("note"))
    }

    @Test("values the app normalises on read are saved normalised: old look dropped, unreadable colour")
    func normalizedOnSave() throws {
        let (root, problems, written) = try loadAndSave(
            #"""
            {"global": {"settingsAppearance": "sepia", "theme": {"base": "red", "mauve": "#FFFFFF"}}}
            """#)
        #expect(problems == [#"Theme colour Background is not a colour ("red")"#])
        #expect(!written.contains("settingsAppearance"))
        #expect(written.contains("\"base\" : \"#1c1a2b\""))  // Ink's background
        #expect(written.contains("\"mauve\" : \"#FFFFFF\""))  // valid colours are kept as written, case included
    }

    @Test("an unreadable entry is left out of the saved file; the others keep their order")
    func unreadableEntryDropped() throws {
        let (root, problems, written) = try loadAndSave(
            #"""
            {"items": [{"key": "a", "label": "A", "type": "shell", "value": "1"}, {"key": "b"},
                       {"key": "c", "label": "C", "type": "shell", "value": "3"}]}
            """#)
        #expect(problems == ["HUD command 2 could not be read"])
        #expect(root.items.map(\.key) == ["a", "c"])
        #expect(!written.contains("\"b\""))
    }

    /// Fixtures that are broken on purpose, with the problems their first read reports.
    static let brokenFixtures: [String: [String]] = [
        "settings-window.json": [
            #"Theme colour Keys is not a colour ("not-a-colour")"#, "HUD command 5 could not be read",
        ]
    ]

    @Test("every dev fixture loads (with only its intended problems) and survives a save and reload unchanged")
    func fixtures() throws {
        let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
        let names = try FileManager.default.contentsOfDirectory(atPath: fixtures.path).filter { $0.hasSuffix(".json") }
        #expect(!names.isEmpty)
        for name in names.sorted() {
            let text = try String(contentsOf: fixtures.appendingPathComponent(name), encoding: .utf8)
            let first = try loadAndSave(text)
            #expect(first.problems == (Self.brokenFixtures[name] ?? []), "\(name)")
            #expect(!first.root.global.triggers.isEmpty, "\(name)")
            let second = try loadAndSave(first.written)
            #expect(second.problems.isEmpty, "\(name): \(second.problems)")
            #expect(second.written == first.written, "\(name)")
            #expect(second.root.items == first.root.items, "\(name)")
            #expect(second.root.globalCommands == first.root.globalCommands, "\(name)")
        }
    }
}
