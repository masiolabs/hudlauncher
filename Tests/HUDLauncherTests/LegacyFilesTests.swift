import Foundation
import Testing
@testable import HUDLauncherCore

/// The one-time move of `~/.cyberlauncher.*` (the app's name before 1.6) to `~/.hudlauncher.*`.
@Suite("Files of the old name")
struct LegacyFilesTests {
    let home: URL

    init() throws {
        home = FileManager.default.temporaryDirectory.appendingPathComponent("cl-legacy-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    func write(_ name: String, _ text: String) throws {
        try Data(text.utf8).write(to: home.appendingPathComponent(name))
    }
    func read(_ name: String) -> String? {
        (try? Data(contentsOf: home.appendingPathComponent(name))).map { String(decoding: $0, as: UTF8.self) }
    }
    func names() throws -> Set<String> { Set(try FileManager.default.contentsOfDirectory(atPath: home.path)) }

    @Test("the old config, backup and logs move to the new names")
    func movesAll() throws {
        for name in [".cyberlauncher.json", ".cyberlauncher.json.bak", ".cyberlauncher.log", ".cyberlauncher.log.1"] {
            try write(name, name)
        }
        let moved = AppPaths.migrateLegacyFiles(in: home)
        #expect(moved.count == 4)
        #expect(
            try names() == [".hudlauncher.json", ".hudlauncher.json.bak", ".hudlauncher.log", ".hudlauncher.log.1"])
        #expect(read(".hudlauncher.json") == ".cyberlauncher.json")
        #expect(read(".hudlauncher.log.1") == ".cyberlauncher.log.1")
    }

    @Test("only the files that exist move; a second run does nothing")
    func movesWhatExistsOnce() throws {
        try write(".cyberlauncher.json", "{}")
        try write(".cyberlauncher.log", "old log")
        #expect(AppPaths.migrateLegacyFiles(in: home) == [".cyberlauncher.json", ".cyberlauncher.log"])
        #expect(try names() == [".hudlauncher.json", ".hudlauncher.log"])
        #expect(AppPaths.migrateLegacyFiles(in: home).isEmpty)
    }

    @Test("nothing moves when the new config already exists")
    func newConfigWins() throws {
        try write(".hudlauncher.json", "new")
        try write(".cyberlauncher.json", "old")
        try write(".cyberlauncher.log", "old log")
        #expect(AppPaths.migrateLegacyFiles(in: home).isEmpty)
        #expect(read(".hudlauncher.json") == "new")
        #expect(read(".cyberlauncher.log") == "old log")
    }

    @Test("nothing moves without an old config, even when an old log is there")
    func noOldConfig() throws {
        try write(".cyberlauncher.log", "old log")
        #expect(AppPaths.migrateLegacyFiles(in: home).isEmpty)
        #expect(try names() == [".cyberlauncher.log"])
    }

    @Test("a new log already there is kept; the old one stays beside it")
    func newLogKept() throws {
        try write(".cyberlauncher.json", "{}")
        try write(".cyberlauncher.log", "old log")
        try write(".hudlauncher.log", "new log")
        #expect(AppPaths.migrateLegacyFiles(in: home) == [".cyberlauncher.json"])
        #expect(read(".hudlauncher.log") == "new log")
        #expect(read(".cyberlauncher.log") == "old log")
    }

    @Test("a symlinked config moves as the link and still reaches its target")
    func symlinkMovesAsLink() throws {
        let target = home.appendingPathComponent("dotfiles-config.json")
        try Data("{\"x\":1}".utf8).write(to: target)
        try FileManager.default.createSymbolicLink(
            atPath: home.appendingPathComponent(".cyberlauncher.json").path, withDestinationPath: target.path)
        #expect(AppPaths.migrateLegacyFiles(in: home) == [".cyberlauncher.json"])
        let link = home.appendingPathComponent(".hudlauncher.json").path
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link) == target.path)
        #expect(read(".hudlauncher.json") == "{\"x\":1}")
        #expect(read("dotfiles-config.json") == "{\"x\":1}")
    }
}
