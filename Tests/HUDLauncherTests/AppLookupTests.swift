import Foundation
import Testing
@testable import HUDLauncherCore

/// How an Open app value is resolved to an app (AppCatalog.appURL). Paths use a temp directory; names use
/// apps that ship with macOS. Nothing is opened.
@Suite("App lookup (AppCatalog.appURL)")
struct AppLookupTests {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("cl-lookup-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("Foo.app"),
            withIntermediateDirectories: true)
    }

    @Test("an absolute path that exists is used as is")
    func existingPath() {
        let path = root.appendingPathComponent("Foo.app").path
        #expect(AppCatalog.appURL(for: path)?.path == path)
    }

    @Test("an absolute path that does not exist gives nil (no name lookup)")
    func missingPath() {
        #expect(AppCatalog.appURL(for: root.appendingPathComponent("Nope.app").path) == nil)
        #expect(AppCatalog.appURL(for: "/Applications/Definitely Not Installed 7f3a.app") == nil)
    }

    @Test("an existing path that is not an app bundle is not an app")
    func nonAppPath() {
        #expect(AppCatalog.appURL(for: "/bin/ls") == nil)
        #expect(AppCatalog.appURL(for: root.path) == nil)
        #expect(AppCatalog.classify("/bin/ls") == .notAnApp)
    }

    @Test("~ is expanded and spaces trimmed before the path check")
    func tilde() {
        #expect(AppCatalog.appURL(for: "~") == nil)  // the home folder is not an app
        let finder = "/System/Library/CoreServices/Finder.app"
        #expect(AppCatalog.appURL(for: " \(finder) ")?.path == finder)
    }

    @Test("a name is also found one folder down, like the completion list (e.g. /Applications/Setapp)")
    func nameInSubfolder() throws {
        let sub = root.appendingPathComponent("Setapp/Bar.app")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        #expect(AppCatalog.appURL(for: "Bar", dirs: [root.path])?.path == sub.path)
        #expect(AppCatalog.appURL(for: "Foo", dirs: [root.path])?.path == root.appendingPathComponent("Foo.app").path)
        #expect(AppCatalog.installedApps(dirs: [root.path]).map(\.name) == ["Bar", "Foo"])
    }

    @Test(
        "a bare name is found in the default folders, with or without .app",
        arguments: [
            ("Finder", "/System/Library/CoreServices/Finder.app"),
            ("Finder.app", "/System/Library/CoreServices/Finder.app"),
            ("Terminal", "/System/Applications/Utilities/Terminal.app"),
        ])
    func nameInDefaultDirs(name: String, path: String) {
        #expect(AppCatalog.appURL(for: name)?.path == path)
    }

    @Test("a bundle identifier is resolved when no folder has an app of that name")
    func bundleIdentifier() {
        #expect(AppCatalog.appURL(for: "com.apple.finder")?.lastPathComponent == "Finder.app")
    }

    @Test("an unknown name gives nil")
    func unknownName() {
        #expect(AppCatalog.appURL(for: "Definitely Not Installed 7f3a") == nil)
    }
}
