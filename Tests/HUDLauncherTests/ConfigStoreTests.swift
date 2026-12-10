import Foundation
import Testing
@testable import HUDLauncherCore

/// ConfigStore on files in a fresh temp directory; never the real config.
@Suite("ConfigStore")
struct ConfigStoreTests {
    let dir: URL
    var url: URL { dir.appendingPathComponent("config.json") }
    var backup: URL { dir.appendingPathComponent("config.json.bak") }

    init() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cl-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    func write(_ text: String) throws { try Data(text.utf8).write(to: url) }
    func read(_ u: URL) throws -> String { String(decoding: try Data(contentsOf: u), as: UTF8.self) }
    /// Moves the file's modification date so a change is seen even within the same instant.
    func touch(_ seconds: TimeInterval) throws {
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(seconds)], ofItemAtPath: url.path)
    }

    static let oneBadItem = """
        {"items": [{"key": "a", "label": "A", "type": "app", "value": "v"}, {"key": "b", "label": "B"}]}
        """

    @Test("backup holds the original file, written before the first save only")
    func backupBeforeFirstSave() throws {
        try write(Self.oneBadItem)
        let store = ConfigStore(url: url, backupURL: backup)
        #expect(store.load())
        #expect(store.problems == ["HUD command 2 could not be read"])
        #expect(!FileManager.default.fileExists(atPath: backup.path))

        var root = store.root
        root.items[0].label = "First save"
        try store.save(root)
        #expect(try read(backup) == Self.oneBadItem)
        #expect(try read(url).contains("First save"))

        root.items[0].label = "Second save"
        try store.save(root)
        #expect(try read(backup) == Self.oneBadItem)
        #expect(try read(url).contains("Second save"))
    }

    @Test("no backup when the last read had no problems; an old backup is replaced next time")
    func backupOnlyAfterProblems() throws {
        try write(#"{"items": []}"#)
        let store = ConfigStore(url: url, backupURL: backup)
        store.load()
        try store.save(store.root)
        #expect(!FileManager.default.fileExists(atPath: backup.path))

        try Data("old backup".utf8).write(to: backup)
        try write("{not json")
        try touch(5)
        #expect(store.load())
        #expect(store.problems.count == 1)
        try store.save(store.root)
        #expect(try read(backup) == "{not json")
    }

    @Test("a missing file gives defaults without a problem; saving creates it")
    func missingFile() throws {
        let store = ConfigStore(url: url, backupURL: backup)
        #expect(store.changedOnDisk)
        #expect(store.load())
        #expect(store.problems.isEmpty)
        #expect(store.root.global.triggers == ["opt+s"])
        #expect(!store.changedOnDisk)
        #expect(!store.load())
        try store.save(store.root)
        #expect(FileManager.default.fileExists(atPath: url.path))
        #expect(!store.changedOnDisk)
    }

    @Test("a file that is not JSON is a problem and the previous config is kept")
    func invalidJSONKeepsRoot() throws {
        try write(#"{"items": [{"key": "a", "label": "A", "type": "app", "value": "v"}]}"#)
        let store = ConfigStore(url: url, backupURL: backup)
        store.load()
        #expect(store.root.items.count == 1)
        try write(#"{"items": [ oops"#)
        try touch(5)
        #expect(store.load())
        #expect(store.root.items.count == 1)
        #expect(store.problems.count == 1)
        #expect(store.problems[0].hasPrefix("The config file could not be read as JSON: "))
    }

    @Test("own writes are not changes on disk; a write by something else is")
    func ownWriteDetection() throws {
        try write("{}")
        let store = ConfigStore(url: url, backupURL: backup)
        store.load()
        #expect(!store.changedOnDisk)
        var root = store.root
        root.items = [HUDCommand(key: "t", label: "T", type: "app", value: "Terminal", iconPath: nil)]
        try store.save(root)
        #expect(!store.changedOnDisk)
        #expect(!store.load())
        #expect(store.root.items == root.items)

        try write(#"{"items": []}"#)
        try touch(5)
        #expect(store.changedOnDisk)
        #expect(store.load())
        #expect(store.root.items.isEmpty)
        #expect(!store.changedOnDisk)
        #expect(store.load(force: true))
    }

    @Test("saved file is pretty-printed with sorted keys and reads back the same")
    func savedFormat() throws {
        let store = ConfigStore(url: url, backupURL: backup)
        var g = GlobalConfig()
        g.triggers = ["ctrl+opt+f19"]
        let root = ConfigRoot(
            global: g, items: [HUDCommand(key: "a", label: "A", type: "shell", value: "true", iconPath: nil)],
            globalCommands: [])
        try store.save(root)
        let text = try read(url)
        #expect(text.contains("\n"))
        let g1 = try #require(text.range(of: "\"global\"")), i1 = try #require(text.range(of: "\"items\""))
        #expect(g1.lowerBound < i1.lowerBound)
        let other = ConfigStore(url: url, backupURL: backup)
        other.load()
        #expect(other.root.global.triggers == ["ctrl+opt+f19"])
        #expect(other.root.items == root.items)
        #expect(other.problems.isEmpty)
    }

    @Test("configBackup is the config path plus .bak")
    func backupPath() {
        #expect(AppPaths.configBackup.path == AppPaths.config.path + ".bak")
    }

    /// The config as a link into another folder (a dotfiles repo), relative like `ln -s repo/config.json`.
    func linkedConfig() throws -> URL {
        let repo = dir.appendingPathComponent("repo")
        try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
        let real = repo.appendingPathComponent("config.json")
        try Data(#"{"items": []}"#.utf8).write(to: real)
        try FileManager.default.createSymbolicLink(atPath: url.path, withDestinationPath: "repo/config.json")
        return real
    }

    @Test("a save through a symlinked config writes the target and keeps the link")
    func saveKeepsLink() throws {
        let real = try linkedConfig()
        let store = ConfigStore(url: url, backupURL: backup)
        store.load()
        var root = store.root
        root.global.triggers = ["ctrl+opt+f19"]
        try store.save(root)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: url.path) == "repo/config.json")
        #expect(try read(real).contains("f19"))
        #expect(PrivateFile.permissions(real) == 0o600)
    }

    @Test("a change to the target of a symlinked config is seen")
    func linkTargetChangeSeen() throws {
        let real = try linkedConfig()
        let store = ConfigStore(url: url, backupURL: backup)
        store.load()
        #expect(!store.changedOnDisk)
        try Data(#"{"items": [], "global": {"triggers": ["ctrl+opt+f19"]}}"#.utf8).write(to: real)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(5)], ofItemAtPath: real.path)
        #expect(store.changedOnDisk)
        #expect(store.load())
        #expect(store.root.global.triggers == ["ctrl+opt+f19"])
    }
}
