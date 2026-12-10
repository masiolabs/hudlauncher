import Foundation
import Testing
@testable import HUDLauncherCore

/// The first launch: when it is one, and the starter set Welcome offers.
@Suite("First run")
struct FirstRunTests {
    func tempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("firstrun-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func freshHomeIsFirstRun() throws {
        let dir = try tempDir()
        #expect(FirstRun.isFirstRun(config: dir.appendingPathComponent("config.json")))
    }

    @Test func existingConfigIsNotFirstRun() throws {
        let dir = try tempDir()
        let empty = dir.appendingPathComponent("empty.json")
        try Data().write(to: empty)
        #expect(!FirstRun.isFirstRun(config: empty))
        let broken = dir.appendingPathComponent("broken.json")
        try Data("{not json".utf8).write(to: broken)
        #expect(!FirstRun.isFirstRun(config: broken))
        let link = dir.appendingPathComponent("link.json")
        try FileManager.default.createSymbolicLink(
            at: link, withDestinationURL: dir.appendingPathComponent("dotfiles/missing.json"))
        #expect(!FirstRun.isFirstRun(config: link))
    }

    @Test func starterSetIsValid() {
        let items = StarterSet.items
        #expect(items.count == 11)
        let keys = items.compactMap { Hotkey($0.key) }
        #expect(keys.count == items.count)
        #expect(Set(keys).count == keys.count)
        let triggers = GlobalConfig().triggers.compactMap(Hotkey.init)
        for (item, key) in zip(items, keys) {
            #expect(BindingRules.itemKeyRefusal(key, triggers: triggers) == nil, "\(item.key)")
            #expect(item.actionType != nil && item.actionType != .shell, "\(item.key)")
            if item.actionType == .window { #expect(WindowCommand(rawValue: item.value) != nil) }
        }
        #expect(items.map(\.key) == ["f", "s", "t", ",", "left", "right", "up", "down", "m", "shift+f", "4"])
    }

    @Test func toggleStarterEntry() {
        let other = HUDCommand(key: "x", label: "Other", type: "app", value: "Notes")
        let all = StarterSet.items + [other]
        let finder = StarterSet.items[0]
        let without = StarterSet.setting(finder, on: false, in: all)
        #expect(!StarterSet.contains(finder, in: without))
        #expect(without.count == all.count - 1)
        #expect(without.contains(other))
        let back = StarterSet.setting(finder, on: true, in: without)
        #expect(StarterSet.contains(finder, in: back))
        #expect(back.count == all.count)
    }

    @Test func takenKeyIsKept() {
        let mine = HUDCommand(key: "F", label: "Firefox", type: "app", value: "Firefox")
        let finder = StarterSet.items[0]
        let items = StarterSet.setting(finder, on: true, in: [mine])
        #expect(items == [mine])
        // Unchecking Finder never removes the user's own command on F.
        #expect(StarterSet.setting(finder, on: false, in: [mine]) == [mine])
    }
}
