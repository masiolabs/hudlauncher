import Foundation

// MARK: - Logger
/// Appends to the log (AppPaths.log, by default ~/.hudlauncher.log) on a background queue; rotates to .log.1 past 1 MB.
/// Both files are owner-only; a symbolic link at the log's place is never written through (nothing is logged then).
final class Logger {
    static let shared = Logger()
    private static let maxSize: UInt64 = 1_000_000
    private let logURL: URL
    private let queue = DispatchQueue(label: "hudlauncher.logger")
    private let formatter = ISO8601DateFormatter()
    private var handle: FileHandle?

    init(url: URL = AppPaths.log) {
        logURL = url
        PrivateFile.tighten(url.appendingPathExtension("1"))
    }

    enum Level: String { case debug = "DEBUG", info = "INFO", warning = "WARN", error = "ERROR" }

    func log(_ level: Level, _ message: String) {
        let line = "[\(formatter.string(from: Date()))] \(level.rawValue) \(message)\n"
        print(line, terminator: "")
        queue.async { self.write(line) }
    }

    /// Blocks until all pending lines are written (used before a crash).
    func flush() { queue.sync { try? handle?.synchronize() } }

    private func write(_ line: String) {
        if handle == nil { openHandle() }
        guard let handle = handle, let data = line.data(using: .utf8) else { return }
        do {
            try handle.write(contentsOf: data)
            if try handle.seekToEnd() > Logger.maxSize { rotate() }
        } catch {
            // Never crash because of logging (e.g. disk full); reopen on the next line.
            try? handle.close()
            self.handle = nil
        }
    }

    private func openHandle() {
        handle = PrivateFile.openForAppend(logURL)
    }

    private func rotate() {
        try? handle?.close()
        handle = nil
        let rotated = logURL.appendingPathExtension("1")
        try? FileManager.default.removeItem(at: rotated)
        try? FileManager.default.moveItem(at: logURL, to: rotated)
    }
}
/// The app's log. What may be written: what the app did and why (bindings matched, actions run by their label and
/// type, service and permission changes, problems). What is never written: shell command text or output, keys typed
/// that match no binding, names of other apps or their windows, the shell environment. DEBUG lines exist only in the
/// dev build (-D CL_DEV) and may name apps and windows to help checks.
enum Log {
    static func debug(_ message: @autoclosure () -> String) {
        #if CL_DEV
            Logger.shared.log(.debug, message())
        #endif
    }
    static func info(_ message: String) { Logger.shared.log(.info, message) }
    static func warning(_ message: String) { Logger.shared.log(.warning, message) }
    static func error(_ message: String) { Logger.shared.log(.error, message) }
}
