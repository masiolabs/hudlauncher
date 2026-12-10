import Darwin
import Foundation

// MARK: - App paths
/// Where the config and the log live.
///
/// Default: `~/.hudlauncher.json` and `~/.hudlauncher.log`.
/// The dev build (`-D CL_DEV`) reads the environment variable `HUDLAUNCHER_HOME`: set to a directory, both live
/// inside it (`config.json`, `hudlauncher.log`), so development never touches the real config and log. Release
/// builds ignore it.
enum AppPaths {
    static let homeOverride: URL? = {
        #if !CL_DEV
            return nil
        #else
            guard let raw = ProcessInfo.processInfo.environment["HUDLAUNCHER_HOME"], !raw.isEmpty else { return nil }
            let dir = URL(fileURLWithPath: NSString(string: raw).expandingTildeInPath, isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir
        #endif
    }()

    /// The user's home, from `~` (honours `HOME`, so tests can point it elsewhere).
    static let userHome = URL(fileURLWithPath: NSString(string: "~").expandingTildeInPath, isDirectory: true)

    static let config: URL =
        homeOverride?.appendingPathComponent("config.json") ?? userHome.appendingPathComponent(".hudlauncher.json")

    /// The copy of the config kept before the first save over a file that had problems (config path + ".bak").
    static let configBackup: URL = URL(fileURLWithPath: config.path + ".bak")

    static let log: URL =
        homeOverride?.appendingPathComponent("hudlauncher.log") ?? userHome.appendingPathComponent(".hudlauncher.log")

    /// System Settings, Privacy & Security > Accessibility.
    static let accessibilitySettings = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")

    // MARK: Files of the old name
    /// The app was called CyberLauncher before 1.6 and kept its files at `~/.cyberlauncher.*`. Each pair is the old
    /// name and the new one, in the user's home.
    static let legacyRenames: [(old: String, new: String)] = [
        (".cyberlauncher.json", ".hudlauncher.json"),
        (".cyberlauncher.json.bak", ".hudlauncher.json.bak"),
        (".cyberlauncher.log", ".hudlauncher.log"),
        (".cyberlauncher.log.1", ".hudlauncher.log.1"),
    ]

    /// Moves the files of the old name to the new names, once: only when the new config does not exist and the old
    /// one does. A file whose new name is already taken stays where it is. A symbolic link is moved as the link (a
    /// config kept in a dotfiles repo stays there, reached through the renamed link). Returns the names moved.
    /// Called before anything writes the log; the release build only (the dev build lives in its own home).
    @discardableResult
    static func migrateLegacyFiles(in home: URL) -> [String] {
        func exists(_ name: String) -> Bool {
            var info = stat()
            return lstat(home.appendingPathComponent(name).path, &info) == 0
        }
        guard let config = legacyRenames.first, !exists(config.new), exists(config.old) else { return [] }
        var moved: [String] = []
        for pair in legacyRenames where exists(pair.old) && !exists(pair.new) {
            let from = home.appendingPathComponent(pair.old).path
            let to = home.appendingPathComponent(pair.new).path
            if rename(from, to) == 0 { moved.append(pair.old) }
        }
        return moved
    }
}
