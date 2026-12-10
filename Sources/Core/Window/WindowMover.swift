import Cocoa

// MARK: - Window mover
/// Runs window commands on the focused window of an app (main thread).
enum WindowMover {
    private static var memory = MaximizeMemory()

    static func perform(_ value: String, app: NSRunningApplication?) {
        guard let command = WindowCommand(rawValue: value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        else {
            Log.warning("Window: unknown command '\(value)'")
            return
        }
        if let direction = command.focusDirection {
            WindowFocuser.perform(direction, app: app)
            return
        }
        guard let app = app ?? NSWorkspace.shared.frontmostApplication else {
            Log.info("Window: no app in front"); return
        }
        if app.processIdentifier == getpid() {
            // Our own Settings is in front: AppKit moves it. Accessibility calls to ourselves from the main thread
            // would wait out their timeout, as the main thread is the one that has to answer them.
            moveOwnWindow(command)
            return
        }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, 1.0)
        guard let window = focusedWindow(of: appElement) else {
            Log.info("Window: the app in front has no window to move")
            return
        }
        let inFullScreen = (AXWindow.attribute(window, "AXFullScreen") as? Bool) ?? false
        if let direction = command.displayDirection {
            moveToDisplay(window, direction, inFullScreen: inFullScreen, appName: app.localizedName)
            return
        }
        if command == .fullscreen {
            let err = AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, (!inFullScreen) as CFBoolean)
            Log.debug(
                "Window: full screen \(inFullScreen ? "off" : "on") for \(app.localizedName ?? "app") (AX \(err.rawValue))"
            )
            return
        }
        if inFullScreen {
            // A half or Maximize leaves full screen first; the animation takes about a second.
            AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, kCFBooleanFalse)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                place(command, window: window, appName: app.localizedName)
            }
            return
        }
        place(command, window: window, appName: app.localizedName)
    }

    private static func place(_ command: WindowCommand, window: AXUIElement, appName: String?) {
        guard let current = AXWindow.frame(of: window) else { Log.warning("Window: cannot read the frame"); return }
        let visible = visibleFrame(around: current)
        let key = AnyHashable(window)
        let target: CGRect
        if command == .maximize {
            target = memory.target(for: key, current: current, visible: visible)
        } else {
            guard let half = WindowCommand.half(command, of: visible) else { return }
            memory.forget(key)
            target = half
        }
        setFrame(window, target)
        let result = AXWindow.frame(of: window)
        if command == .maximize, WindowCommand.same(target, visible), let got = result {
            memory.maximized(key, at: got)
        }
        Log.debug("Window: \(command.title) for \(appName ?? "app") -> \(AXWindow.describe(result))")
    }

    private static func moveOwnWindow(_ command: WindowCommand) {
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow, window.isVisible else {
            Log.info("Window: the app in front has no window to move")
            return
        }
        let current = AXWindow.topLeft(window.frame)
        if let direction = command.displayDirection {
            let screens = screenFrames()
            guard let from = WindowDisplay.screenIndex(of: current, screens: screens.map(\.frame)),
                let to = WindowDisplay.neighbor(
                    of: from, window: current, screens: screens.map(\.frame), direction: direction)
            else {
                Log.debug("Window: \(command.title) for HUD Launcher: no screen that way")
                return
            }
            let target = WindowDisplay.movedKeepingSize(current, from: screens[from].visible, to: screens[to].visible)
            window.setFrame(AXWindow.topLeft(target), display: true, animate: false)
            Log.debug("Window: \(command.title) for HUD Launcher -> \(AXWindow.describe(target))")
            return
        }
        guard
            let target = WindowCommand.ownWindowFrame(command, current: current, visible: visibleFrame(around: current))
        else {
            Log.info("Window: \(command.title) does not apply to HUD Launcher's own window")
            return
        }
        // topLeft flips around the primary screen's height, so applying it again turns AX back into AppKit.
        window.setFrame(AXWindow.topLeft(target), display: true, animate: false)
        Log.debug("Window: \(command.title) for HUD Launcher -> \(AXWindow.describe(target))")
    }

    // MARK: - To the neighbouring display
    /// Moves `window` to the screen next to its own that way, keeping its place relative to the screen. A window in
    /// native full screen leaves it, moves, and enters full screen there. No screen that way: nothing happens.
    private static func moveToDisplay(
        _ window: AXUIElement, _ direction: FocusDirection, inFullScreen: Bool, appName: String?
    ) {
        let name = "To display \(direction.rawValue)"
        let screens = screenFrames()
        guard let current = AXWindow.frame(of: window),
            let from = WindowDisplay.screenIndex(of: current, screens: screens.map(\.frame))
        else {
            Log.warning("Window: \(name): cannot read the frame"); return
        }
        guard
            let to = WindowDisplay.neighbor(
                of: from, window: current, screens: screens.map(\.frame), direction: direction)
        else {
            Log.debug("Window: \(name) for \(appName ?? "app"): no screen that way")
            return
        }
        memory.forget(AnyHashable(window))
        guard inFullScreen else {
            // Raised after the move: when the target display shows another app's full-screen Space, the window
            // lands on that display's desktop, out of sight; raising it makes macOS switch the display there.
            placeOnDisplay(window, from: screens[from].visible, to: screens[to].visible, name: name, appName: appName) {
                AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
                AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            }
            return
        }
        // Full screen lives on its own Space: leave it, move, enter it again on the target screen.
        AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, kCFBooleanFalse)
        waitForFullScreen(window, false) { left in
            guard left else { Log.warning("Window: \(name): the window did not leave full screen"); return }
            placeOnDisplay(window, from: screens[from].visible, to: screens[to].visible, name: name, appName: appName) {
                AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, kCFBooleanTrue)
                waitForFullScreen(window, true) { entered in
                    Log.debug(
                        "Window: \(name): full screen again \(entered ? "on" : "REFUSED at") \(AXWindow.describe(AXWindow.frame(of: window)))"
                    )
                }
            }
        }
    }

    /// Sets the mapped frame on the target screen. Right after a window crosses to another screen, macOS still
    /// clamps its size to the old screen for about 0.1 s (measured on macOS 27), so the result is read
    /// back and the frame set again every 50 ms until it holds, for at most 0.5 s. `done` runs after that.
    private static func placeOnDisplay(
        _ window: AXUIElement, from: CGRect, to: CGRect, name: String, appName: String?,
        done: @escaping () -> Void = {}
    ) {
        guard let current = AXWindow.frame(of: window) else {
            Log.warning("Window: cannot read the frame"); done(); return
        }
        let target = WindowDisplay.mapped(current, from: from, to: to)
        setFrame(window, target)
        let started = Date()
        func settle() {
            let got = AXWindow.frame(of: window)
            if let got, !WindowCommand.same(got, target), Date().timeIntervalSince(started) < 0.5 {
                setFrame(window, target)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: settle)
                return
            }
            // An app that refuses the size (a minimum size) may leave the window over the edge: pull it back.
            if let got, !WindowCommand.same(got, target) {
                var origin = WindowDisplay.kept(got, on: to).origin
                if origin != got.origin {
                    AXUIElementSetAttributeValue(
                        window, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &origin)!)
                }
            }
            Log.debug(
                "Window: \(name) for \(appName ?? "app") -> \(AXWindow.describe(AXWindow.frame(of: window))) (asked \(AXWindow.describe(target)))"
            )
            done()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: settle)
    }

    /// Calls `done(true)` once AXFullScreen reads `want` and the frame has settled (3 polls alike), or `done(false)`
    /// after `limit` seconds. Polls on the main queue, never blocking it.
    private static func waitForFullScreen(
        _ window: AXUIElement, _ want: Bool, limit: TimeInterval = 4, done: @escaping (Bool) -> Void
    ) {
        let started = Date()
        var last: CGRect?
        var stable = 0
        func poll() {
            let state = (AXWindow.attribute(window, "AXFullScreen") as? Bool) ?? false
            let frame = AXWindow.frame(of: window)
            if state == want {
                stable = frame == last ? stable + 1 : 0
                if stable >= 3 { done(true); return }
            }
            last = frame
            if Date().timeIntervalSince(started) > limit { done(false); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: poll)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: poll)
    }

    /// Every screen's frame and visible frame, in AX coordinates.
    private static func screenFrames() -> [(frame: CGRect, visible: CGRect)] {
        NSScreen.screens.map { (AXWindow.topLeft($0.frame), AXWindow.topLeft($0.visibleFrame)) }
    }

    // MARK: - AX helpers
    private static func focusedWindow(of app: AXUIElement) -> AXUIElement? {
        if let w = AXWindow.attribute(app, kAXFocusedWindowAttribute) { return (w as! AXUIElement) }
        return (AXWindow.attribute(app, kAXWindowsAttribute) as? [AXUIElement])?.first
    }

    /// Size, position, size: the second size fixes one the app clamped while the window still sat near an edge.
    private static func setFrame(_ window: AXUIElement, _ r: CGRect) {
        var size = r.size, origin = r.origin
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &size)!)
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &origin)!)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &size)!)
    }

    /// The visible frame of the screen holding the window's centre, in AX coordinates.
    private static func visibleFrame(around frame: CGRect) -> CGRect {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let screen =
            NSScreen.screens.first { AXWindow.topLeft($0.frame).contains(center) } ?? NSScreen.main
            ?? NSScreen.screens[0]
        return AXWindow.topLeft(screen.visibleFrame)
    }
}
