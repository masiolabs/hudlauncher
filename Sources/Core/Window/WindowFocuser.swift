import Cocoa

// MARK: - Window focuser
/// Runs a focus command on the screen's windows (main thread).
enum WindowFocuser {
    private struct OnScreen { let pid: pid_t; let frame: CGRect }

    /// Windows this size or smaller (either side, in points) are not focus targets.
    private static let minWindowSide: CGFloat = 80
    /// When to check that the raised window really came on top.
    private static let reRaiseDelay: TimeInterval = 0.15

    /// `app` is the app whose focused window is the start (the app in front before the HUD opened); nil = the app in front.
    static func perform(_ direction: FocusDirection, app: NSRunningApplication?) {
        let started = Date()
        let all = onScreenWindows()
        let front = app ?? NSWorkspace.shared.frontmostApplication
        var currentFrame: CGRect?
        var currentPid: pid_t?
        if let front, front.processIdentifier == getpid() {
            // Our own Settings is in front: read it directly, not through Accessibility to ourselves.
            if let w = NSApp.keyWindow ?? NSApp.mainWindow, w.isVisible {
                currentFrame = AXWindow.topLeft(w.frame); currentPid = getpid()
            }
        } else if let front {
            let el = AXUIElementCreateApplication(front.processIdentifier)
            AXUIElementSetMessagingTimeout(el, 1.0)
            if let w = AXWindow.attribute(el, kAXFocusedWindowAttribute), let f = AXWindow.frame(of: w as! AXUIElement)
            {
                currentFrame = f; currentPid = front.processIdentifier
            }
        }
        if currentFrame == nil, let first = all.first { currentFrame = first.frame; currentPid = first.pid }
        guard let cur = currentFrame else { Log.debug("Focus \(direction.rawValue): no windows"); return }
        let others = all.filter { !($0.pid == currentPid && WindowCommand.same($0.frame, cur)) }
        guard
            let index = WindowFocus.pick(
                from: cur, windows: others.map { WindowFocus.Candidate(frame: $0.frame) },
                direction: direction)
        else {
            Log.debug("Focus \(direction.rawValue): nothing that way from \(AXWindow.describe(cur))")
            return
        }
        let target = others[index]
        let result = raise(pid: target.pid, frame: target.frame)
        let name = NSRunningApplication(processIdentifier: target.pid)?.localizedName ?? "app"
        Log.debug(
            "Focus \(direction.rawValue): \(AXWindow.describe(cur)) -> \(name) \(AXWindow.describe(target.frame)); \(result); \(Int(Date().timeIntervalSince(started) * 1000)) ms"
        )
    }

    /// Normal windows on screen (current Space), front to back, without tiny ones. Our Settings window counts
    /// (the user moves to it too); the HUD does not - it is not a layer-0 window.
    private static func onScreenWindows() -> [OnScreen] {
        guard
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]]
        else { return [] }
        return list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                let b = info[kCGWindowBounds as String] as? [String: CGFloat],
                let w = b["Width"], let h = b["Height"], w > minWindowSide, h > minWindowSide
            else { return nil }
            return OnScreen(pid: pid, frame: CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: w, height: h))
        }
    }

    /// AXMain then AXRaise on the window matched by frame, then activate the app without its other windows (the
    /// order the AeroSpace window manager uses); after 150 ms, if another window is on top, raise once more (the
    /// re-raise AltTab does: the first raise does not always stick).
    private static func raise(pid: pid_t, frame target: CGRect) -> String {
        if pid == getpid() {
            // Our own window (Settings): AppKit, not Accessibility to ourselves.
            guard
                let w = NSApp.windows.first(where: {
                    $0.isVisible && WindowCommand.same(AXWindow.topLeft($0.frame), target)
                })
            else {
                return "own window not found"
            }
            w.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return "own window"
        }
        let el = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(el, 1.0)
        let windows = (AXWindow.attribute(el, kAXWindowsAttribute) as? [AXUIElement]) ?? []
        let match = windows.first { AXWindow.frame(of: $0).map { WindowCommand.same($0, target) } ?? false }
        if let m = match {
            AXUIElementSetAttributeValue(m, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(m, kAXRaiseAction as CFString)
        }
        let app = NSRunningApplication(processIdentifier: pid)
        var how = activate(app)
        DispatchQueue.main.asyncAfter(deadline: .now() + reRaiseDelay) {
            guard let top = onScreenWindows().first, !(top.pid == pid && WindowCommand.same(top.frame, target)) else {
                return
            }
            if let m = match { AXUIElementPerformAction(m, kAXRaiseAction as CFString) }
            how = activate(app)
            Log.debug("Focus: another window was on top after 150 ms, raised again (\(how))")
        }
        return (match == nil ? "window not matched by AX, app activated" : "raised") + (how.isEmpty ? "" : ", \(how)")
    }

    /// Activates the app without its other windows. While Settings is open HUD Launcher is a regular app in the
    /// background, and macOS refuses its own request to activate another app (activate returns false). The
    /// platform's way for this (macOS 14 cooperative activation) is to activate the target on behalf of the app
    /// that is active now; it goes through every time, also for fast repeated moves.
    private static func activate(_ app: NSRunningApplication?) -> String {
        guard let app else { return "no app" }
        if app.activate(options: []) { return "" }
        guard let active = NSWorkspace.shared.frontmostApplication, active != app else { return "activation refused" }
        return app.activate(from: active, options: []) ? "activated on behalf of the active app" : "activation refused"
    }

}
