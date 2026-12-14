import Foundation
import Testing
@testable import HUDLauncherCore

/// SettingsModel: HUD commands and global keys as one shape, edits by index, and the conflict lookups behind
/// "Use anyway". Model only; no window.
@Suite("Settings model")
struct SettingsModelTests {
    static let hud = [
        HUDCommand(key: "t", label: "Terminal", type: "app", value: "Terminal", iconPath: "/x/Terminal.app"),
        HUDCommand(key: "e", label: "Echo", type: "shell", value: "echo", iconPath: nil),
    ]
    static let globals = [
        GlobalKey(trigger: "btn4", label: "Back", type: "keys", value: "cmd+["),
        GlobalKey(trigger: "cmd+shift+k", label: "Note", type: "shell", value: "date"),
        GlobalKey(trigger: "f13", label: "Left", type: "window", value: "left"),
    ]

    /// A hotkey from a literal this file knows to be valid.
    func hk(_ text: String) -> Hotkey { Hotkey(text)! }

    func model() -> SettingsModel {
        let m = SettingsModel()
        m.global.triggers = ["opt+s", "btn5"]
        m.items = Self.hud
        m.globalCommands = Self.globals
        return m
    }

    // MARK: - HUD items <-> global keys

    @Test("HUD entries are the items themselves, iconPath included")
    func hudEntries() {
        #expect(model().entries(.hud) == Self.hud)
    }

    @Test("global entries carry the trigger in key; non-app entries have no icon path")
    func globalEntries() {
        let entries = model().entries(.global)
        #expect(
            entries == [
                HUDCommand(key: "btn4", label: "Back", type: "keys", value: "cmd+[", iconPath: nil),
                HUDCommand(key: "cmd+shift+k", label: "Note", type: "shell", value: "date", iconPath: nil),
                HUDCommand(key: "f13", label: "Left", type: "window", value: "left", iconPath: nil),
            ])
    }

    @Test("a global entry written back unchanged leaves the global key as it was (non-app types)")
    func globalRoundTrip() {
        let m = model()
        for (i, entry) in m.entries(.global).enumerated() { m.set(.global, at: i, entry) }
        #expect(m.globalCommands == Self.globals)
    }

    @Test("a global Open app key keeps a picked app its name would not find, as its path")
    func globalAppKeepsPickedPath() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cl-pick-\(UUID().uuidString)")
        let app = dir.appendingPathComponent("Picked Elsewhere 9c1.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        let m = SettingsModel()
        m.append(
            .global, HUDCommand(key: "f15", label: "P", type: "app", value: "Picked Elsewhere 9c1", iconPath: app.path))
        #expect(m.globalCommands[0].value == app.path)
        // The editor sees the name with the path as its icon; written back unchanged, the path stays.
        let shown = m.entries(.global)[0]
        #expect(shown.value == "Picked Elsewhere 9c1" && shown.iconPath == app.path)
        m.set(.global, at: 0, shown)
        #expect(m.globalCommands[0].value == app.path)
    }

    @Test("a global Open app key whose name finds the picked app stores the name")
    func globalAppByName() {
        let m = SettingsModel()
        let finder = "/System/Library/CoreServices/Finder.app"
        m.append(.global, HUDCommand(key: "f15", label: "F", type: "app", value: "Finder", iconPath: finder))
        #expect(m.globalCommands[0].value == "Finder")
        #expect(m.entries(.global)[0].iconPath == finder)
    }

    @Test("a HUD entry written back keeps every field, iconPath included")
    func hudRoundTrip() {
        let m = model()
        for (i, entry) in m.entries(.hud).enumerated() { m.set(.hud, at: i, entry) }
        #expect(m.items == Self.hud)
    }

    @Test("set writes a global entry's key as the trigger")
    func setGlobal() {
        let m = model()
        m.set(.global, at: 1, HUDCommand(key: "ctrl+n", label: "New", type: "keys", value: "cmd+n"))
        #expect(m.globalCommands[1] == GlobalKey(trigger: "ctrl+n", label: "New", type: "keys", value: "cmd+n"))
        #expect(m.globalCommands[0] == Self.globals[0] && m.globalCommands[2] == Self.globals[2])
    }

    @Test("append adds at the end of the right list; a global entry's key becomes the trigger")
    func append() {
        let m = model()
        let entry = HUDCommand(key: "f14", label: "Date", type: "shell", value: "date")
        m.append(.hud, entry)
        m.append(.global, entry)
        #expect(m.items.last == entry && m.items.count == 3)
        #expect(m.globalCommands.last == GlobalKey(trigger: "f14", label: "Date", type: "shell", value: "date"))
        #expect(m.globalCommands.count == 4)
    }

    @Test("remove takes out the entry at the index; out-of-range set and remove do nothing")
    func removeAndOutOfRange() {
        let m = model()
        m.remove(.global, at: 0)
        #expect(m.globalCommands == Array(Self.globals.dropFirst()))
        m.remove(.hud, at: 1)
        #expect(m.items == [Self.hud[0]])

        let n = model()
        let entry = HUDCommand(key: "z", label: "Z", type: "shell", value: "z")
        n.set(.hud, at: 5, entry)
        n.set(.global, at: -1, entry)
        n.remove(.hud, at: 2)
        n.remove(.global, at: 3)
        #expect(n.items == Self.hud && n.globalCommands == Self.globals)
    }

    @Test("changed forwards to onChange with the immediate flag; immediate by default")
    func changed() {
        let m = model()
        var seen: [Bool] = []
        m.onChange = { seen.append($0) }
        m.changed()
        m.changed(immediate: false)
        #expect(seen == [true, false])
    }

    // MARK: - Conflicts

    @Test("trigger conflict: a HUD trigger is found by hotkey whatever the spelling; its own slot is skipped")
    func triggerConflictWithTrigger() throws {
        let m = model()
        let hit = try #require(m.triggerConflict(hk("option+S"), except: .globalCommand(0)))
        #expect(hit.owner == "HUD trigger 1")
        #expect(m.triggerConflict(hk("opt+s"), except: .trigger(0)) == nil)
        #expect(m.triggerConflict(hk("btn5"), except: .trigger(0))?.owner == "HUD trigger 2")
    }

    @Test("releasing a trigger conflict removes that trigger and tells the other sections")
    func releaseTrigger() throws {
        let m = model()
        var told = 0
        m.onOtherSectionsChanged = { told += 1 }
        let hit = try #require(m.triggerConflict(hk("btn5"), except: .globalCommand(0)))
        hit.release()
        #expect(m.global.triggers == ["opt+s"])
        #expect(told == 1)
    }

    @Test("trigger conflict with a global key names it; releasing clears its trigger and keeps the entry")
    func triggerConflictWithGlobalKey() throws {
        let m = model()
        var told = 0
        m.onOtherSectionsChanged = { told += 1 }
        let hit = try #require(m.triggerConflict(hk("shift+cmd+k"), except: .trigger(0)))
        #expect(hit.owner == "global key «Note»")
        #expect(m.triggerConflict(hk("cmd+shift+k"), except: .globalCommand(1)) == nil)
        hit.release()
        #expect(m.globalCommands[1].trigger == "")
        #expect(m.globalCommands[1].label == "Note" && m.globalCommands.count == 3)
        #expect(told == 1)
    }

    @Test("HUD triggers are looked up before global keys")
    func triggerBeforeGlobalKey() throws {
        let m = model()
        m.globalCommands.append(GlobalKey(trigger: "opt+s", label: "Dup", type: "shell", value: "x"))
        #expect(m.triggerConflict(hk("opt+s"), except: .globalCommand(0))?.owner == "HUD trigger 1")
    }

    @Test("no conflict for a free hotkey")
    func noConflict() throws {
        let m = model()
        #expect(m.triggerConflict(hk("ctrl+f1"), except: .trigger(0)) == nil)
        #expect(m.itemConflict(hk("q"), except: 0) == nil)
    }

    @Test("item conflict: another HUD command with the hotkey; releasing clears its key and tells the others")
    func itemConflict() throws {
        let m = model()
        var told = 0
        m.onOtherSectionsChanged = { told += 1 }
        #expect(m.itemConflict(hk("t"), except: 0) == nil)
        let hit = try #require(m.itemConflict(hk("T"), except: 1))
        #expect(hit.owner == "HUD command «Terminal»")
        hit.release()
        #expect(m.items[0].key == "")
        #expect(m.items[0].label == "Terminal")
        #expect(told == 1)
    }

    @Test("a release finds the entry again by its hotkey, even if the list changed since the lookup")
    func releaseRefindsEntry() throws {
        let m = model()
        let hit = try #require(m.triggerConflict(hk("btn5"), except: .globalCommand(0)))
        m.global.triggers.insert("ctrl+f2", at: 0)  // btn5 is now at index 2, index 1 is opt+s
        hit.release()
        #expect(m.global.triggers == ["ctrl+f2", "opt+s"])

        let gone = try #require(m.itemConflict(hk("e"), except: 0))
        m.items.removeLast()
        gone.release()  // the entry is gone: nothing happens
        #expect(m.items == [Self.hud[0]])

        let moved = try #require(m.triggerConflict(hk("cmd+shift+k"), except: .trigger(0)))
        m.globalCommands.removeFirst()  // Note is now at index 0
        moved.release()
        #expect(m.globalCommands.map(\.trigger) == ["", "f13"])
    }

    @Test("a release never clears the entry that is taking the hotkey")
    func releaseSkipsNewOwner() throws {
        let m = model()
        let hit = try #require(m.itemConflict(hk("t"), except: 1))
        m.items[1].key = "t"  // Use anyway: the field commits first, then releases
        hit.release()
        #expect(m.items.map(\.key) == ["", "t"])

        let trig = try #require(m.triggerConflict(hk("btn5"), except: .trigger(0)))
        m.global.triggers[0] = "btn5"
        trig.release()
        #expect(m.global.triggers == ["btn5"])
    }

    // MARK: - Not active marks
    @Test("Not active: of two equal bindings only the later is marked; a trigger past the fifth is marked")
    func notArmedOnlyLater() {
        let m = model()
        m.global.triggers = ["opt+s", "alt+s", "f1", "f2", "f3", "f4"]
        m.globalCommands = [GlobalKey(trigger: "opt+s", label: "Clash", type: "shell", value: "date")]
        #expect(m.notArmedReason(.trigger(0)) == nil)
        #expect(m.notArmedReason(.trigger(1))?.hasPrefix("Already used by HUD trigger 1") == true)
        #expect(m.notArmedReason(.trigger(2)) == nil)
        #expect(m.notArmedReason(.trigger(5))?.contains("At most 5") == true)
        #expect(m.notArmedReason(.globalCommand(0))?.hasPrefix("Already used by HUD trigger 1") == true)
        m.items = [Self.hud[0], HUDCommand(key: "t", label: "Twin", type: "app", value: "Twin", iconPath: nil)]
        #expect(m.notArmedReason(.hudItem(0)) == nil)
        #expect(m.notArmedReason(.hudItem(1)) != nil)
    }

    @Test("Not active: an entry of an unknown type is marked with its type")
    func notArmedUnknownType() {
        let m = model()
        m.items.append(HUDCommand(key: "z", label: "Future", type: "plugin", value: "v", iconPath: nil))
        #expect(m.notArmedReason(.hudItem(2)) == BindingRules.reasonUnknownType("plugin"))
    }
}
