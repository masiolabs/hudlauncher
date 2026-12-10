import Cocoa

// MARK: - App catalog
/// An installed app for Open app completion; `name` has no ".app".
struct AppEntry: Equatable {
    let name: String
    let path: String
}

/// Installed apps for completion in the Open app editor, and whether a value is an app.
enum AppCatalog {
    /// Where apps are looked up by name (AppCatalog.appURL), in order.
    static let defaultDirs: [String] = [
        "/Applications", "/System/Applications", "/System/Applications/Utilities", "/Applications/Utilities",
        NSString(string: "~/Applications").expandingTildeInPath, "/System/Library/CoreServices",
    ]

    /// The app an Open app value names: a path to an app bundle (`~` expanded; anything else at a path is not an
    /// app), else a name looked up like the completion list does (each folder, then its subfolders one level down,
    /// e.g. /Applications/Setapp), else a bundle identifier. Nil when nothing matches.
    static func appURL(for rawName: String, dirs: [String] = defaultDirs) -> URL? {
        let fm = FileManager.default
        let name = NSString(string: rawName.trimmingCharacters(in: .whitespacesAndNewlines)).expandingTildeInPath
        guard !name.isEmpty else { return nil }
        if name.hasPrefix("/") {
            return classify(name) == .app ? URL(fileURLWithPath: name) : nil
        }
        let bundleName = name.hasSuffix(".app") ? name : "\(name).app"
        for dir in dirs {
            let path = (dir as NSString).appendingPathComponent(bundleName)
            if fm.fileExists(atPath: path) { return URL(fileURLWithPath: path) }
        }
        for dir in dirs {
            guard let names = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for sub in names.sorted() where !sub.hasPrefix(".") && !sub.hasSuffix(".app") {
                let path = ((dir as NSString).appendingPathComponent(sub) as NSString).appendingPathComponent(
                    bundleName)
                if fm.fileExists(atPath: path) { return URL(fileURLWithPath: path) }
            }
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: name) { return url }
        return nil
    }

    /// The `.app` bundles in each dir and in its subfolders one level down (never inside a bundle), one per name
    /// (the first dir wins), sorted by name case-insensitively.
    static func installedApps(dirs: [String] = defaultDirs) -> [AppEntry] {
        let fm = FileManager.default
        var seen: Set<String> = []
        var apps: [AppEntry] = []
        func add(_ path: String) {
            let name = String((path as NSString).lastPathComponent.dropLast(4))
            guard !name.isEmpty, seen.insert(name.lowercased()).inserted else { return }
            apps.append(AppEntry(name: name, path: path))
        }
        func isDirectory(_ path: String) -> Bool {
            var dir: ObjCBool = false
            return fm.fileExists(atPath: path, isDirectory: &dir) && dir.boolValue
        }
        for dir in dirs {
            guard let names = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            var subfolders: [String] = []
            for name in names.sorted() where !name.hasPrefix(".") {
                let path = (dir as NSString).appendingPathComponent(name)
                guard isDirectory(path) else { continue }
                if name.hasSuffix(".app") { add(path) } else { subfolders.append(path) }
            }
            for folder in subfolders {
                guard let names = try? fm.contentsOfDirectory(atPath: folder) else { continue }
                for name in names.sorted() where name.hasSuffix(".app") && !name.hasPrefix(".") {
                    let path = (folder as NSString).appendingPathComponent(name)
                    if isDirectory(path) { add(path) }
                }
            }
        }
        return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Apps whose name matches `query` (case-insensitive): prefix matches first, then a word of the name starting
    /// with it, then the name containing it; at most `limit`. An empty query matches nothing.
    static func matches(_ query: String, in apps: [AppEntry], limit: Int = 8) -> [AppEntry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty, limit > 0 else { return [] }
        var prefix: [AppEntry] = [], word: [AppEntry] = [], contains: [AppEntry] = []
        for app in apps {
            let name = app.name.lowercased()
            if name.hasPrefix(q) {
                prefix.append(app)
            } else if name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { $0.hasPrefix(q) })
            {
                word.append(app)
            } else if name.contains(q) {
                contains.append(app)
            }
        }
        return Array((prefix + word + contains).prefix(limit))
    }

    enum Kind: Equatable { case name, app, notAnApp, missing }

    /// A path (starting with `/` or `~`) is an app bundle, something else, or missing; anything else is an app name.
    static func classify(_ value: String) -> Kind {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("/") || trimmed.hasPrefix("~") else { return .name }
        let path = NSString(string: trimmed).expandingTildeInPath
        var dir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &dir) else { return .missing }
        return dir.boolValue && (path as NSString).lastPathComponent.hasSuffix(".app") ? .app : .notAnApp
    }
}
