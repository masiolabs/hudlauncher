import Darwin
import Foundation

// MARK: - Private files
/// The config, its backup and the log hold the user's commands and habits, so they are readable by their owner only
/// (mode 0600). Writes never follow a symbolic link planted at the log's place.
enum PrivateFile {
    static let mode: mode_t = 0o600

    /// Writes `data` to a new owner-only file next to `url`, then renames it over `url` (atomic replace).
    static func writeAtomically(_ data: Data, to url: URL) throws {
        let dir = url.deletingLastPathComponent()
        let temp = dir.appendingPathComponent(".\(url.lastPathComponent).\(getpid()).\(UUID().uuidString).tmp")
        let fd = open(temp.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, mode)
        guard fd >= 0 else { throw posixError(errno, temp) }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        do {
            try handle.write(contentsOf: data)
            try handle.synchronize()
            try handle.close()
            guard rename(temp.path, url.path) == 0 else { throw posixError(errno, url) }
        } catch {
            unlink(temp.path)
            throw error
        }
    }

    /// Opens `url` for appending, creating it owner-only. Refuses (nil) when `url` is a symbolic link or not a
    /// regular file. An existing file readable by others is made owner-only.
    static func openForAppend(_ url: URL) -> FileHandle? {
        let fd = open(url.path, O_WRONLY | O_APPEND | O_CREAT | O_NOFOLLOW | O_CLOEXEC, mode)
        guard fd >= 0 else { return nil }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
            close(fd)
            return nil
        }
        if info.st_mode & 0o077 != 0 { fchmod(fd, mode) }
        return FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    }

    /// Makes an existing regular file owner-only when others can read or write it. A missing file or a symbolic
    /// link is left alone (chmod would change the link's target).
    static func tighten(_ url: URL) {
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_mode & 0o077 != 0 else { return }
        chmod(url.path, mode)
    }

    /// The permission bits of the file at `url` (not following a link), nil when it does not exist.
    static func permissions(_ url: URL) -> mode_t? {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return nil }
        return info.st_mode & 0o777
    }

    private static func posixError(_ code: Int32, _ url: URL) -> Error {
        NSError(
            domain: NSPOSIXErrorDomain, code: Int(code),
            userInfo: [NSFilePathErrorKey: url.path, NSLocalizedDescriptionKey: String(cString: strerror(code))])
    }
}
