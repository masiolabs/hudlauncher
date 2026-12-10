import Foundation

// MARK: - Shell runner
/// The outcome of one shell command run. Tails are the last 2 KB of the output as UTF-8 (lossy).
struct ShellResult: Equatable {
    let exitCode: Int32
    let started: Date
    let duration: TimeInterval
    let stdoutTail: String
    let stderrTail: String
}

/// Runs Run shell actions in the user's login shell and keeps the last result of each command.
///
/// The login shell's environment is resolved once (`resolveEnvironment`), then every command runs as
/// `<shell> -c <command>` with it. A run started while the environment is being resolved waits for it.
/// Resolving runs the user's start-up files, so it never happens at launch: the first run starts it, and
/// AppController resolves it again each time Settings opens (the user may have changed their shell setup).
final class ShellRunner {
    static let shared = ShellRunner()
    /// Posted on the main queue after a run finished; `object` is the command String.
    static let didFinish = Notification.Name("ShellRunner.didFinish")
    static let tailBytes = 2048

    let shell: String
    private let lock = NSLock()
    private var resolvedEnvironment: [String: String]
    private var results: [String: ShellResult] = [:]
    private var resolveRequested = false
    private let resolving = DispatchGroup()
    private let queue = DispatchQueue(label: "hudlauncher.shell", attributes: .concurrent)
    /// The longest a run waits for the login shell's environment before it runs with what there is.
    private static let environmentWait: TimeInterval = 10

    /// The environment commands run with: the app's own until the login shell's was resolved.
    var environment: [String: String] { lock.withLock { resolvedEnvironment } }
    /// Resolving the login shell's environment was started (by a run or by `resolveEnvironment`).
    var environmentRequested: Bool { lock.withLock { resolveRequested } }

    /// A run resolves the login shell's environment first when nothing has resolved it yet (off in tests: resolving
    /// reads the user's start-up files and writes the log).
    let resolvesOnFirstRun: Bool

    init(shell: String = ShellRunner.userShell(), resolveOnFirstRun: Bool = true) {
        self.shell = shell
        resolvesOnFirstRun = resolveOnFirstRun
        resolvedEnvironment = ProcessInfo.processInfo.environment
    }

    // MARK: - Login shell

    /// The user's shell from the user database, `/bin/zsh` if there is none.
    static func userShell() -> String {
        if let entry = getpwuid(getuid()), let raw = entry.pointee.pw_shell {
            let shell = String(cString: raw)
            if !shell.isEmpty, FileManager.default.isExecutableFile(atPath: shell) { return shell }
        }
        return "/bin/zsh"
    }

    /// Arguments that make the login shell print `marker` and then its environment, NUL-separated.
    static func resolveArguments(interactive: Bool, marker: String) -> [String] {
        let quoted = "'" + marker.replacingOccurrences(of: "'", with: "'\\''") + "'"
        let script = "printf '%s' \(quoted); env -0"
        return (interactive ? ["-l", "-i", "-c"] : ["-l", "-c"]) + [script]
    }

    /// The environment printed after the LAST `marker` in `output` (shell start-up noise may precede it);
    /// nil when the marker is missing or nothing follows it.
    static func parseEnvironment(_ output: Data, marker: String) -> [String: String]? {
        let bytes = [UInt8](output)
        let needle = [UInt8](marker.utf8)
        guard !needle.isEmpty, bytes.count >= needle.count else { return nil }
        var start: Int?
        var i = bytes.count - needle.count
        while i >= 0 {
            if bytes[i] == needle[0] && Array(bytes[i..<(i + needle.count)]) == needle {
                start = i + needle.count; break
            }
            i -= 1
        }
        guard let from = start else { return nil }
        var env: [String: String] = [:]
        for chunk in bytes[from...].split(separator: 0, omittingEmptySubsequences: true) {
            let entry = String(decoding: chunk, as: UTF8.self)
            guard let eq = entry.firstIndex(of: "="), eq != entry.startIndex else { continue }
            env[String(entry[..<eq])] = String(entry[entry.index(after: eq)...])
        }
        return env.isEmpty ? nil : env
    }

    /// Resolves the login shell's environment in the background: `-l -i` first, then `-l` only, else the current
    /// one is kept. Each attempt is killed after `timeout`. `completion` runs on the main queue.
    func resolveEnvironment(timeout: TimeInterval = 5, completion: (() -> Void)? = nil) {
        lock.withLock { resolveRequested = true }
        resolving.enter()
        queue.async { [self] in
            defer {
                resolving.leave()
                if let completion = completion { DispatchQueue.main.async(execute: completion) }
            }
            let marker = "__HUDLAUNCHER_ENV_\(UUID().uuidString)__"
            let base = ProcessInfo.processInfo.environment
            for interactive in [true, false] {
                let args = ShellRunner.resolveArguments(interactive: interactive, marker: marker)
                let started = Date()
                let out = ShellRunner.execute(shell, args, environment: base, timeout: timeout)
                let mode = interactive ? "-l -i" : "-l"
                if out.timedOut {
                    Log.warning("Login shell environment (\(shell) \(mode)) timed out after \(timeout)s")
                    continue
                }
                if out.exitCode == 0, let env = ShellRunner.parseEnvironment(out.stdout, marker: marker) {
                    lock.withLock { resolvedEnvironment = env }
                    let ms = Int(Date().timeIntervalSince(started) * 1000)
                    Log.info("Login shell environment resolved (\(shell) \(mode), \(ms) ms)")
                    return
                }
                Log.warning("Login shell environment (\(shell) \(mode)) failed: exit \(out.exitCode)")
            }
            Log.warning("Login shell environment not resolved; keeping the app's own")
        }
    }

    // MARK: - Running commands

    /// Runs `<shell> -c <command>` with `environment`, stdin from /dev/null. On exit stores the result, posts
    /// `didFinish` and calls `completion` on the main queue. A background child that keeps the output open does
    /// not delay the result. No thread is blocked while the command runs, however long that is, and only the end
    /// of its output is kept in memory.
    func run(_ command: String, completion: ((ShellResult) -> Void)? = nil) {
        if resolvesOnFirstRun && !environmentRequested { resolveEnvironment() }
        // Starts once the environment is resolved or after `environmentWait`, whichever comes first.
        let start = Once { [self] in
            let started = Date()
            // A few bytes more than the tail, so that `tail` sees the cut and drops a split character.
            ShellRunner.launch(
                shell, ["-c", command], environment: environment, limit: ShellRunner.tailBytes + 4
            ) { [self] out in
                let result = ShellResult(
                    exitCode: out.exitCode, started: started,
                    duration: Date().timeIntervalSince(started),
                    stdoutTail: ShellRunner.tail(out.stdout), stderrTail: ShellRunner.tail(out.stderr))
                lock.withLock { results[command] = result }
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: ShellRunner.didFinish, object: command)
                    completion?(result)
                }
            }
        }
        resolving.notify(queue: queue, execute: start.run)
        queue.asyncAfter(deadline: .now() + ShellRunner.environmentWait, execute: start.run)
    }

    /// The last result of `command` (by its exact text) since the app started.
    func lastResult(for command: String) -> ShellResult? { lock.withLock { results[command] } }

    /// The last `tailBytes` of `data` as UTF-8, without a cut character at the start.
    static func tail(_ data: Data) -> String {
        var bytes = data.suffix(tailBytes)
        if bytes.count < data.count {
            while let first = bytes.first, first & 0xC0 == 0x80 { bytes = bytes.dropFirst() }
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// Runs an action the first time `run` is called, from whichever caller comes first; later calls do nothing.
    private final class Once {
        private let lock = NSLock()
        private var action: (() -> Void)?

        init(_ action: @escaping () -> Void) { self.action = action }

        func run() {
            let action = lock.withLock { () -> (() -> Void)? in
                defer { self.action = nil }
                return self.action
            }
            action?()
        }
    }

    // MARK: - Process plumbing

    struct Output { var exitCode: Int32; var stdout: Data; var stderr: Data; var timedOut: Bool }

    /// Runs a process to its exit (or until `timeout`, then SIGKILL). With `limit`, only the last `limit` bytes of
    /// each stream are kept. Blocking; call off the main thread.
    static func execute(
        _ executable: String, _ arguments: [String], environment: [String: String],
        timeout: TimeInterval?, limit: Int? = nil
    ) -> Output {
        let done = DispatchSemaphore(value: 0)
        let box = OutputBox()
        let process = launch(executable, arguments, environment: environment, limit: limit) { out in
            box.set(out)
            done.signal()
        }
        var timedOut = false
        if let process = process, let timeout = timeout {
            if done.wait(timeout: .now() + timeout) == .timedOut {
                timedOut = true
                kill(process.processIdentifier, SIGKILL)  // interactive shells ignore SIGTERM
                done.wait()
            }
        } else {
            done.wait()
        }
        var out = box.get()
        out.timedOut = timedOut
        return out
    }

    /// Starts a process and calls `completion` once, when it exits, with its exit code and output; no thread waits
    /// meanwhile. The pipes are read as data arrives, and what is left is taken at exit without waiting for EOF, so
    /// a child left holding a pipe cannot delay the result. With `limit`, only the last `limit` bytes of each stream
    /// are kept. Returns the running process, or nil when it could not start (then `completion` has already run,
    /// with exit code 127 and the reason in stderr).
    @discardableResult
    static func launch(
        _ executable: String, _ arguments: [String], environment: [String: String], limit: Int? = nil,
        completion: @escaping (Output) -> Void
    ) -> Process? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        let outPipe = Pipe(), errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        let stdout = Collector(outPipe.fileHandleForReading, limit: limit)
        let stderr = Collector(errPipe.fileHandleForReading, limit: limit)
        // The handler holds the process (and the collectors) until it exits, then lets go of it.
        process.terminationHandler = { [process] _ in
            let code =
                process.terminationReason == .uncaughtSignal
                ? 128 + process.terminationStatus : process.terminationStatus
            process.terminationHandler = nil
            completion(Output(exitCode: code, stdout: stdout.finish(), stderr: stderr.finish(), timedOut: false))
        }
        do {
            try process.run()
        } catch {
            process.terminationHandler = nil
            stdout.stop()
            stderr.stop()
            completion(
                Output(
                    exitCode: 127, stdout: Data(),
                    stderr: Data("Could not start \(executable): \(error.localizedDescription)".utf8),
                    timedOut: false))
            return nil
        }
        // Our copies of the write ends must be closed, or EOF never comes.
        try? outPipe.fileHandleForWriting.close()
        try? errPipe.fileHandleForWriting.close()
        return process
    }

    /// Hands an `Output` from the thread that produced it to the one waiting for it.
    private final class OutputBox {
        private let lock = NSLock()
        private var output = Output(exitCode: -1, stdout: Data(), stderr: Data(), timedOut: false)

        func set(_ value: Output) { lock.withLock { output = value } }
        func get() -> Output { lock.withLock { output } }
    }

    /// The last `limit` bytes appended to it (all of them when `limit` is nil).
    struct TailBuffer {
        let limit: Int?
        private var bytes: [UInt8] = []

        init(limit: Int?) { self.limit = limit }

        var data: Data { Data(bytes) }

        mutating func append<C: Collection>(_ chunk: C) where C.Element == UInt8 {
            guard let limit = limit else { bytes.append(contentsOf: chunk); return }
            if chunk.count >= limit {
                bytes = Array(chunk.suffix(limit))
                return
            }
            bytes.append(contentsOf: chunk)
            if bytes.count > limit { bytes.removeFirst(bytes.count - limit) }
        }
    }

    /// Collects a pipe's data as it arrives; `finish` takes what is left without waiting for EOF. The read end is
    /// non-blocking, so neither path can hang on a pipe that a background child keeps open.
    private final class Collector {
        private let handle: FileHandle
        private let lock = NSLock()
        private var buffer: TailBuffer

        init(_ handle: FileHandle, limit: Int?) {
            self.handle = handle
            buffer = TailBuffer(limit: limit)
            let fd = handle.fileDescriptor
            _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
            handle.readabilityHandler = { [weak self] h in
                guard let self = self else { h.readabilityHandler = nil; return }
                if self.drain() { h.readabilityHandler = nil }
            }
        }

        func stop() { handle.readabilityHandler = nil }

        func finish() -> Data {
            handle.readabilityHandler = nil
            _ = drain()
            return lock.withLock { buffer.data }
        }

        /// Reads everything available now; true at EOF.
        private func drain() -> Bool {
            lock.withLock {
                var chunk = [UInt8](repeating: 0, count: 16384)
                while true {
                    let n = read(handle.fileDescriptor, &chunk, chunk.count)
                    if n > 0 { buffer.append(chunk[0..<n]); continue }
                    return n == 0
                }
            }
        }
    }
}
