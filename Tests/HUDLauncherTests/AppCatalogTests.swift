import Foundation
import Testing
@testable import HUDLauncherCore

/// Fake app folders in a temp directory; only `classify` of system paths reads the real disk.
@Suite("AppCatalog")
struct AppCatalogTests {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("cl-apps-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func mkdir(_ path: String) throws {
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent(path), withIntermediateDirectories: true)
    }
    func path(_ p: String) -> String { root.appendingPathComponent(p).path }

    @Test("a command-line program's path is not an app; an app bundle is; a name is a name")
    func cliPathIsNotAnApp() throws {
        try mkdir("bin")
        try Data("#!/bin/sh\n".utf8).write(to: root.appendingPathComponent("bin/mytool"))
        try mkdir("Tool.app/Contents")
        #expect(AppCatalog.classify(path("bin/mytool")) == .notAnApp)
        #expect(AppCatalog.classify(path("bin")) == .notAnApp)
        #expect(AppCatalog.classify(path("Tool.app")) == .app)
        #expect(AppCatalog.classify(path("Tool.app") + "/") == .app)
        #expect(AppCatalog.classify(path("Gone.app")) == .missing)
        #expect(AppCatalog.classify("/bin/ls") == .notAnApp)
        #expect(AppCatalog.classify("Terminal") == .name)
        #expect(AppCatalog.classify("com.apple.Terminal") == .name)
        #expect(AppCatalog.classify("~/no-such-thing-cl-test") == .missing)
    }

    @Test("installed apps: bundles in each dir and one subfolder down, not inside bundles; first dir wins; sorted")
    func installedApps() throws {
        for p in [
            "A/Zed.app/Contents/Helpers/Inner.app", "A/alpha.app", "A/Tools/Beta.app", "A/Tools/Deep/Gamma.app",
            "A/NotAnApp", "B/Zed.app", "B/Delta.app",
        ] {
            try mkdir(p)
        }
        try Data().write(to: root.appendingPathComponent("A/File.app"))  // a file named .app is not a bundle
        let apps = AppCatalog.installedApps(dirs: [path("A"), path("B"), path("Missing")])
        #expect(apps.map(\.name) == ["alpha", "Beta", "Delta", "Zed"])
        #expect(apps.first { $0.name == "Zed" }?.path == path("A/Zed.app"))
        #expect(apps.first { $0.name == "Beta" }?.path == path("A/Tools/Beta.app"))
    }

    @Test("matches: prefix first, then word prefix, then contains; case-insensitive; limited")
    func matches() {
        let apps = ["Activity Monitor", "Calculator", "Calendar", "Google Chrome", "Mail", "System Monitor", "Xcode"]
            .map { AppEntry(name: $0, path: "/Applications/\($0).app") }
        #expect(AppCatalog.matches("cal", in: apps).map(\.name) == ["Calculator", "Calendar"])
        #expect(AppCatalog.matches("MON", in: apps).map(\.name) == ["Activity Monitor", "System Monitor"])
        #expect(
            AppCatalog.matches("c", in: apps).map(\.name)
                == ["Calculator", "Calendar", "Google Chrome", "Activity Monitor", "Xcode"])
        #expect(AppCatalog.matches("ai", in: apps).map(\.name) == ["Mail"])
        #expect(AppCatalog.matches("c", in: apps, limit: 2).count == 2)
        #expect(AppCatalog.matches("  ", in: apps).isEmpty)
        #expect(AppCatalog.matches("zzz", in: apps).isEmpty)
    }

    @Test("apps are looked up by name in the catalog's dirs, /Applications first")
    func defaultDirs() {
        #expect(AppCatalog.defaultDirs.first == "/Applications")
        #expect(AppCatalog.defaultDirs.contains("/System/Applications/Utilities"))
        #expect(AppCatalog.defaultDirs.allSatisfy { $0.hasPrefix("/") })
    }
}
