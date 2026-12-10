import Foundation
import Testing
@testable import HUDLauncherCore

/// Real processes, but only /bin/sh and /bin/zsh with harmless commands; resolveEnvironment is not run here
/// (it would read the user's dotfiles and write the log).
@Suite("ShellRunner")
struct ShellRunnerTests {
    @Test("login shell arguments: -l -i -c, then -l -c; the script prints the marker then env -0")
    func loginShellArguments() throws {
        let interactive = ShellRunner.resolveArguments(interactive: true, marker: "MARK")
        #expect(Array(interactive.prefix(3)) == ["-l", "-i", "-c"])
        #expect(interactive.count == 4)
        let login = ShellRunner.resolveArguments(interactive: false, marker: "MARK")
        #expect(Array(login.prefix(2)) == ["-l", "-c"])
        #expect(login.count == 3)
        let script = try #require(login.last)
        #expect(script.contains("MARK"))
        #expect(script.hasSuffix("env -0"))

        // The script really prints marker + environment (run through /bin/sh without -l, nothing user-specific).
        let out = ShellRunner.execute(
            "/bin/sh", ["-c", script], environment: ["PATH": "/usr/bin:/bin", "FOO": "a=b\nc"],
            timeout: 5)
        #expect(out.exitCode == 0)
        let env = try #require(ShellRunner.parseEnvironment(out.stdout, marker: "MARK"))
        #expect(env["FOO"] == "a=b\nc")
        #expect(env["PATH"] == "/usr/bin:/bin")
    }

    @Test("the login shell is not run when the runner is made, only by the first run or an explicit resolve")
    func environmentResolvedLazily() async {
        let app = ShellRunner(shell: "/bin/sh")
        #expect(app.resolvesOnFirstRun)
        #expect(!app.environmentRequested)

        let runner = ShellRunner(shell: "/bin/sh", resolveOnFirstRun: false)
        let result = await withCheckedContinuation { cont in runner.run("true") { cont.resume(returning: $0) } }
        #expect(result.exitCode == 0)
        #expect(!runner.environmentRequested)
    }

    @Test("parseEnvironment takes what follows the last marker; nil without a marker")
    func parseEnvironment() {
        let noise =
            Data("MARK motd noise\n".utf8) + Data("MARK".utf8) + Data("A=1\u{0}B=x=y\u{0}EMPTY=\u{0}junk\u{0}".utf8)
        let env = ShellRunner.parseEnvironment(noise, marker: "MARK")
        #expect(env == ["A": "1", "B": "x=y", "EMPTY": ""])
        #expect(ShellRunner.parseEnvironment(Data("A=1\u{0}".utf8), marker: "MARK") == nil)
        #expect(ShellRunner.parseEnvironment(Data("MARK".utf8), marker: "MARK") == nil)
        #expect(ShellRunner.parseEnvironment(Data(), marker: "MARK") == nil)
    }

    @Test("a marker with a quote is quoted safely")
    func quotedMarker() throws {
        let script = try #require(ShellRunner.resolveArguments(interactive: false, marker: "it's").last)
        let out = ShellRunner.execute("/bin/sh", ["-c", script], environment: ["X": "1"], timeout: 5)
        #expect(ShellRunner.parseEnvironment(out.stdout, marker: "it's")?["X"] == "1")
    }

    @Test("userShell is an executable path")
    func userShell() {
        let shell = ShellRunner.userShell()
        #expect(shell.hasPrefix("/"))
        #expect(FileManager.default.isExecutableFile(atPath: shell))
    }

    private func run(_ runner: ShellRunner, _ command: String) async -> ShellResult {
        await withCheckedContinuation { cont in runner.run(command) { cont.resume(returning: $0) } }
    }

    @Test("the last result of each command is kept: exit code, error text, time and duration")
    func lastResultKept() async throws {
        let runner = ShellRunner(shell: "/bin/sh", resolveOnFirstRun: false)
        #expect(runner.lastResult(for: "exit 3") == nil)
        let before = Date()
        let failed = await run(runner, "echo out; echo boom >&2; exit 3")
        #expect(failed.exitCode == 3)
        #expect(failed.stderrTail == "boom\n")
        #expect(failed.stdoutTail == "out\n")
        #expect(failed.started >= before.addingTimeInterval(-1))
        #expect(failed.duration >= 0 && failed.duration < 5)
        #expect(runner.lastResult(for: "echo out; echo boom >&2; exit 3") == failed)

        let missing = await run(runner, "no_such_command_cl_test")
        #expect(missing.exitCode == 127)
        #expect(missing.stderrTail.contains("not found"))

        let ok = await run(runner, "exit 3")
        #expect(ok.exitCode == 3)
        #expect(runner.lastResult(for: "exit 3")?.exitCode == 3)
        _ = await run(runner, "true")
        #expect(runner.lastResult(for: "true")?.exitCode == 0)
        #expect(runner.lastResult(for: "exit 3")?.exitCode == 3)  // other commands keep theirs
    }

    @Test("a background child holding the pipe does not delay the result")
    func backgroundChild() async {
        let runner = ShellRunner(shell: "/bin/sh", resolveOnFirstRun: false)
        let result = await run(runner, "sleep 3 & echo started")
        #expect(result.exitCode == 0)
        #expect(result.stdoutTail == "started\n")
        #expect(result.duration < 2)
    }

    @Test("multi-line commands run, and the environment is passed")
    func multiLine() async {
        let runner = ShellRunner(shell: "/bin/sh", resolveOnFirstRun: false)
        let result = await run(runner, "A=1\nB=2\necho $((A+B))\necho \"$HOME\" >&2")
        #expect(result.stdoutTail == "3\n")
        #expect(result.stderrTail == (ProcessInfo.processInfo.environment["HOME"] ?? "") + "\n")
    }

    @Test("didFinish is posted on the main queue with the command")
    func didFinishPosted() async {
        let runner = ShellRunner(shell: "/bin/sh", resolveOnFirstRun: false)
        let command = "echo notify-\(UUID().uuidString)"
        let box = Box()
        let token = NotificationCenter.default.addObserver(forName: ShellRunner.didFinish, object: nil, queue: nil) {
            note in
            if note.object as? String == command { box.mainThread = Thread.isMainThread; box.seen = true }
        }
        _ = await run(runner, command)
        NotificationCenter.default.removeObserver(token)
        #expect(box.seen)
        #expect(box.mainThread)
    }

    final class Box: @unchecked Sendable { var seen = false; var mainThread = false }

    @Test("tails keep the last 2 KB and never start inside a character")
    func tails() {
        let long = Data(String(repeating: "a", count: 3000).utf8) + Data("end".utf8)
        let tail = ShellRunner.tail(long)
        #expect(tail.utf8.count == 2048)
        #expect(tail.hasSuffix("end"))
        let accents = Data(String(repeating: "é", count: 1500).utf8)  // 3000 bytes, 2 each
        let t2 = ShellRunner.tail(accents)
        #expect(!t2.contains("\u{FFFD}"))
        #expect(t2.allSatisfy { $0 == "é" })
    }

    @Test("a tail buffer fed more than its limit keeps exactly the last bytes")
    func tailBuffer() {
        var buffer = ShellRunner.TailBuffer(limit: 8)
        buffer.append(Array("abc".utf8))
        #expect(buffer.data == Data("abc".utf8))
        buffer.append(Array("defghij".utf8))
        #expect(buffer.data == Data("cdefghij".utf8))
        for _ in 0..<1000 { buffer.append(Array("0123456789".utf8)) }
        #expect(buffer.data == Data("23456789".utf8))
        buffer.append(Array(repeating: UInt8(ascii: "x"), count: 100))
        #expect(buffer.data == Data(repeating: UInt8(ascii: "x"), count: 8))
    }

    @Test("a process with a byte limit keeps only the end of its output")
    func executeKeepsBoundedTail() {
        let out = ShellRunner.execute(
            "/bin/sh", ["-c", "yes | head -c 5000000; printf end; yes | head -c 3000000 >&2"],
            environment: ["PATH": "/usr/bin:/bin"], timeout: 30, limit: 100)
        #expect(out.exitCode == 0)
        #expect(out.stdout.count == 100)
        #expect(String(decoding: out.stdout, as: UTF8.self).hasSuffix("y\nend"))
        #expect(out.stderr.count == 100)
    }

    @Test("a command with a lot of output gives a 2 KB tail")
    func lotsOfOutput() async {
        let runner = ShellRunner(shell: "/bin/sh", resolveOnFirstRun: false)
        let result = await run(runner, "yes | head -c 5000000; printf end")
        #expect(result.exitCode == 0)
        #expect(result.stdoutTail.utf8.count == ShellRunner.tailBytes)
        #expect(result.stdoutTail.hasSuffix("y\nend"))
    }

    @Test("many long-running commands do not hold up a quick one")
    func longRunsDoNotBlock() async {
        let runner = ShellRunner(shell: "/bin/sh", resolveOnFirstRun: false)
        let long = Box()
        for i in 0..<70 { runner.run("sleep 3 # \(i)") { _ in long.seen = true } }
        let started = Date()
        let quick = await run(runner, "echo quick")
        #expect(quick.stdoutTail == "quick\n")
        #expect(Date().timeIntervalSince(started) < 2)
        #expect(!long.seen)
        // Let the sleeps finish so that they do not outlive the test.
        let deadline = Date().addingTimeInterval(15)
        while (0..<70).contains(where: { runner.lastResult(for: "sleep 3 # \($0)") == nil }), Date() < deadline {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        #expect((0..<70).allSatisfy { runner.lastResult(for: "sleep 3 # \($0)")?.exitCode == 0 })
    }

    @Test("a shell that does not exist gives exit code 127 and says why")
    func missingShell() async {
        let runner = ShellRunner(shell: "/nonexistent/shell", resolveOnFirstRun: false)
        let result = await run(runner, "true")
        #expect(result.exitCode == 127)
        #expect(result.stderrTail.contains("/nonexistent/shell"))
    }
}
