import Foundation

// MARK: - Config store
/// Reads and writes the config file, remembers what the last read could not read, keeps a backup before the first
/// save over a file that had problems, and tells its own writes from changes made by something else
/// Used from the main thread.
final class ConfigStore {
    let url: URL
    let backupURL: URL

    /// The config as last read or saved; defaults until loaded.
    private(set) var root = ConfigRoot(global: GlobalConfig(), items: [], globalCommands: nil)
    /// Problems of the last read: unreadable entries and colours, or the whole file not being JSON (then `root`
    /// keeps its previous value). Kept after a save until the next read.
    private(set) var problems: [String] = []

    /// What this store last saw on disk (its own read or write): nil = no file.
    private var known: FileStamp?
    private var everChecked = false
    /// The last read had problems and the file has not been backed up since.
    private var backupPending = false

    private struct FileStamp: Equatable { let modified: Date?; let size: Int? }

    init(url: URL = AppPaths.config, backupURL: URL = AppPaths.configBackup) {
        self.url = url
        self.backupURL = backupURL
    }

    /// The file's modification date (or existence) differs from the one this store last read or wrote.
    var changedOnDisk: Bool { !everChecked || stamp() != known }

    /// Re-reads the file when it changed on disk (or with `force`); true if it read. A missing file gives defaults
    /// without a problem. The config and its backup are made owner-only when others could read them.
    @discardableResult
    func load(force: Bool = false) -> Bool {
        guard force || changedOnDisk else { return false }
        PrivateFile.tighten(target)
        PrivateFile.tighten(backupURL)
        everChecked = true
        known = stamp()
        guard let data = try? Data(contentsOf: url) else {
            root = ConfigRoot(global: GlobalConfig(), items: [], globalCommands: nil)
            problems = []
            backupPending = false
            return true
        }
        do {
            root = try JSONDecoder().decode(ConfigRoot.self, from: data)
            problems = root.problems
        } catch {
            problems = [ConfigStore.notJSONPrefix + ConfigStore.describe(error)]
        }
        backupPending = !problems.isEmpty
        return true
    }

    /// Writes `root` atomically (pretty-printed, sorted keys) to an owner-only file. Before the first save after a
    /// read with problems, copies the file on disk to `backupURL` (owner-only), replacing an older backup.
    func save(_ root: ConfigRoot) throws {
        if backupPending, FileManager.default.fileExists(atPath: url.path) {
            try PrivateFile.writeAtomically(try Data(contentsOf: url), to: backupURL)
        }
        backupPending = false
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try PrivateFile.writeAtomically(try encoder.encode(root), to: target)
        self.root = root
        everChecked = true
        known = stamp()
    }

    /// The file the config lives in: `url`, or where a symbolic link at `url` finally points (a dotfiles repo often
    /// links the config). Reads, change detection and saves go to the target, so a save keeps the link.
    var target: URL { ConfigStore.resolveLinks(url) }

    /// Follows symbolic links from `url` (relative targets against the link's folder), at most 32 of them. A link
    /// whose target does not exist yet resolves to that target, so the first save creates it.
    static func resolveLinks(_ url: URL) -> URL {
        var current = url
        for _ in 0..<32 {
            guard let dest = try? FileManager.default.destinationOfSymbolicLink(atPath: current.path) else {
                return current
            }
            current =
                dest.hasPrefix("/")
                ? URL(fileURLWithPath: dest)
                : current.deletingLastPathComponent().appendingPathComponent(dest)
        }
        return current
    }

    private func stamp() -> FileStamp? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: target.path) else { return nil }
        return FileStamp(modified: attrs[.modificationDate] as? Date, size: (attrs[.size] as? NSNumber)?.intValue)
    }

    /// A short English description of a JSON reading error.
    /// How the one problem of a file that is not valid JSON begins (Settings words its banner from it).
    static let notJSONPrefix = "The config file could not be read as JSON: "

    static func describe(_ error: Error) -> String {
        if let decoding = error as? DecodingError {
            switch decoding {
            case .dataCorrupted(let context):
                let underlying = (context.underlyingError as NSError?)?.userInfo[NSDebugDescriptionErrorKey] as? String
                return underlying ?? context.debugDescription
            case .typeMismatch(_, let context), .valueNotFound(_, let context), .keyNotFound(_, let context):
                return context.debugDescription
            @unknown default:
                return String(describing: error)
            }
        }
        return error.localizedDescription
    }
}
