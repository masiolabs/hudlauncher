import Foundation
import Testing
@testable import HUDLauncherCore

/// Owner-only config, backup and log files, and a log that never writes through a symbolic link.
@Suite("Private files")
struct PrivateFileTests {
    let dir: URL

    init() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cl-private-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    func file(_ name: String) -> URL { dir.appendingPathComponent(name) }
    func makeOpen(_ url: URL, _ text: String = "x") throws {
        try Data(text.utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
    }
    func read(_ url: URL) throws -> String { String(decoding: try Data(contentsOf: url), as: UTF8.self) }

    @Test("an atomic write creates an owner-only file and replaces an open one")
    func atomicWriteIsOwnerOnly() throws {
        let url = file("config.json")
        try PrivateFile.writeAtomically(Data("one".utf8), to: url)
        #expect(PrivateFile.permissions(url) == 0o600)
        try makeOpen(url)
        try PrivateFile.writeAtomically(Data("two".utf8), to: url)
        #expect(PrivateFile.permissions(url) == 0o600)
        #expect(try read(url) == "two")
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".tmp") }
        #expect(leftovers.isEmpty)
    }

    @Test("tighten makes an open file owner-only and leaves links and missing files alone")
    func tightenOpenFile() throws {
        let url = file("old.log")
        try makeOpen(url)
        PrivateFile.tighten(url)
        #expect(PrivateFile.permissions(url) == 0o600)

        let target = file("target")
        try makeOpen(target)
        let link = file("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        PrivateFile.tighten(link)
        #expect(PrivateFile.permissions(target) == 0o644)

        PrivateFile.tighten(file("missing"))
        #expect(PrivateFile.permissions(file("missing")) == nil)
    }

    @Test("append creates an owner-only file and tightens an existing open one")
    func appendIsOwnerOnly() throws {
        let fresh = file("fresh.log")
        let handle = try #require(PrivateFile.openForAppend(fresh))
        try handle.write(contentsOf: Data("a\n".utf8))
        try handle.close()
        #expect(PrivateFile.permissions(fresh) == 0o600)

        let old = file("old.log")
        try makeOpen(old, "old\n")
        let again = try #require(PrivateFile.openForAppend(old))
        try again.write(contentsOf: Data("new\n".utf8))
        try again.close()
        #expect(PrivateFile.permissions(old) == 0o600)
        #expect(try read(old) == "old\nnew\n")
    }

    @Test("append refuses a symbolic link: the link's target is never written")
    func appendRefusesLink() throws {
        let target = file("elsewhere")
        try makeOpen(target, "keep")
        let link = file("app.log")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        #expect(PrivateFile.openForAppend(link) == nil)

        let logger = Logger(url: link)
        logger.log(.info, "must not land in the target")
        logger.flush()
        #expect(try read(target) == "keep")
    }

    @Test("the logger writes an owner-only log and tightens an open rotated log")
    func loggerFilesOwnerOnly() throws {
        let url = file("app.log")
        let rotated = url.appendingPathExtension("1")
        try makeOpen(rotated)
        let logger = Logger(url: url)
        logger.log(.info, "hello")
        logger.flush()
        #expect(PrivateFile.permissions(url) == 0o600)
        #expect(PrivateFile.permissions(rotated) == 0o600)
        #expect(try read(url).hasSuffix("] INFO hello\n"))
    }

    @Test("a config save and its backup are owner-only; loading tightens an open config")
    func configFilesOwnerOnly() throws {
        let url = file("config.json")
        let backup = file("config.json.bak")
        try makeOpen(url, #"{"items": [{"key": "b", "label": "B"}]}"#)
        let store = ConfigStore(url: url, backupURL: backup)
        store.load()
        #expect(PrivateFile.permissions(url) == 0o600)
        try store.save(store.root)
        #expect(PrivateFile.permissions(url) == 0o600)
        #expect(PrivateFile.permissions(backup) == 0o600)
    }
}
