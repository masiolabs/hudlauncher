import Foundation
import Testing
@testable import HUDLauncherCore

/// Save and Discard: Settings edits a draft of the config; only Save writes it, Discard returns to the last save.
/// Model only; no window.
@Suite("Settings draft")
struct SettingsDraftTests {
    static let items = [
        HUDCommand(key: "h", label: "Tile Top", type: "window", value: "top", iconPath: nil),
        HUDCommand(key: "t", label: "Terminal", type: "app", value: "Terminal", iconPath: "/x/Terminal.app"),
    ]
    static let globals = [GlobalKey(trigger: "f13", label: "Left", type: "window", value: "left")]

    func loaded() -> SettingsModel {
        let m = SettingsModel()
        var global = GlobalConfig()
        global.triggers = ["opt+s"]
        m.load(global: global, items: Self.items, globalCommands: Self.globals, problems: [])
        return m
    }

    @Test("nothing is written before Save; Discard returns the draft to the last save")
    func saveAndDiscard() throws {
        let m = loaded()
        var written: [SettingsModel.Snapshot] = []
        m.items[0].value = "bottom"
        #expect(written.isEmpty)
        try m.save { written.append($0) }
        m.items[0].value = "left"
        m.global.triggers.removeAll()
        m.discard()
        #expect(written.count == 1)
        #expect(written[0].items[0].value == "bottom")
        #expect(written[0].global.triggers == ["opt+s"])
        #expect(m.items[0].value == "bottom")
        #expect(m.global.triggers == ["opt+s"])
        #expect(!m.isDirty)
    }

    @Test("a failed write keeps the changes unsaved")
    func failedSaveStaysDirty() {
        struct Denied: Error {}
        let m = loaded()
        m.items[1].label = "Shell"
        #expect(throws: Denied.self) { try m.save { _ in throw Denied() } }
        #expect(m.isDirty)
        #expect(m.items[1].label == "Shell")
        #expect(m.saved.items == Self.items)
    }

    @Test("dirty follows the values: a change, a change back, Discard, a new load")
    func dirtyFollowsChanges() {
        let m = loaded()
        #expect(!m.isDirty)
        m.items[1].label = "Term"
        #expect(m.isDirty)
        m.discard()
        #expect(!m.isDirty)
        #expect(m.items[1].label == "Terminal")
        m.items[1].label = "Term"
        m.items[1].label = "Terminal"
        #expect(!m.isDirty)  // changed back by hand
        m.remove(.global, at: 0)
        #expect(m.isDirty)  // a delete is a change
        m.load(global: m.saved.global, items: Self.items, globalCommands: Self.globals, problems: [])
        #expect(!m.isDirty)
    }

    @Test("an empty trigger row that was never recorded is not a change, and is not written")
    func emptyTriggerIsNotAChange() throws {
        let m = loaded()
        m.global.triggers.append("")
        #expect(!m.isDirty)
        m.global.triggers.insert("btn5", at: 0)
        var written: [SettingsModel.Snapshot] = []
        try m.save { written.append($0) }
        #expect(written[0].global.triggers == ["btn5", "opt+s"])
    }

    @Test("a key held by a deleted, not yet saved command counts as free")
    func deletedKeyIsFree() throws {
        let m = loaded()
        let key = try #require(Hotkey("h"))
        #expect(m.itemConflict(key, except: 1) != nil)
        m.remove(.hud, at: 0)
        #expect(m.itemConflict(key, except: 0) == nil)
    }

    @Test("the file on disk differs from the last save only when its content does")
    func outsideChangeIsCompared() {
        let m = loaded()
        #expect(m.isSaved(m.saved))
        var other = m.saved
        other.items.removeLast()
        #expect(!m.isSaved(other))
    }
}
