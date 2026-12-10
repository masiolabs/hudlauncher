import Cocoa

// MARK: - Window commands
/// The "window" action: HUD Launcher moves the front window itself through Accessibility, so it works in any app.
/// macOS's own tiling exists only as Window-menu items, which some apps (e.g. Alacritty) lack, and it ignores
/// whole-screen windows. Coordinates here are AX ones: top-left origin at the primary screen.
enum WindowCommand: String, CaseIterable {
    case left, right, top, bottom, maximize, fullscreen
    // Focus by direction: moves keyboard focus, not the window (see WindowFocus.swift).
    case focusLeft = "focus-left", focusRight = "focus-right", focusUp = "focus-up", focusDown = "focus-down"
    // To the neighbouring display: moves the window to the screen that way (see WindowDisplay.swift).
    case displayLeft = "display-left", displayRight = "display-right", displayUp = "display-up"
    case displayDown = "display-down"

    /// The Window form's groups, in order: the window's place, focus by direction, move to a display.
    static let pickerGroups: [[WindowCommand]] = [
        [.left, .right, .maximize, .top, .bottom, .fullscreen],
        [.focusLeft, .focusRight, .focusUp, .focusDown],
        [.displayLeft, .displayRight, .displayUp, .displayDown],
    ]

    /// The short text the Window form shows under the pictures for the chosen command's group.
    var pickerText: String {
        switch self {
        case .left, .right, .top, .bottom, .maximize:
            return "Acts on the window that was in front before the HUD opened (for a global key: the window in "
                + "front). It fills that part of the screen edge to edge; Maximize again puts the window back."
        case .fullscreen:
            return "Works like the window's green button, on the window that was in front before the HUD opened."
        case .focusLeft, .focusRight, .focusUp, .focusDown:
            return "Focus moves to the nearest visible window on that side: straight first, else diagonally."
        case .displayLeft, .displayRight, .displayUp, .displayDown:
            return "The window goes to the display on that side and keeps its place there: a half stays a half, "
                + "full screen stays full screen."
        }
    }

    var title: String {
        switch self {
        case .left: return "Left half"
        case .right: return "Right half"
        case .top: return "Top half"
        case .bottom: return "Bottom half"
        case .maximize: return "Maximize"
        case .fullscreen: return "Full screen"
        case .focusLeft: return "Focus left"
        case .focusRight: return "Focus right"
        case .focusUp: return "Focus up"
        case .focusDown: return "Focus down"
        case .displayLeft: return "To display left"
        case .displayRight: return "To display right"
        case .displayUp: return "To display up"
        case .displayDown: return "To display down"
        }
    }

    /// The direction of a focus command; nil for the commands that move the window.
    var focusDirection: FocusDirection? {
        switch self {
        case .focusLeft: return .left
        case .focusRight: return .right
        case .focusUp: return .up
        case .focusDown: return .down
        default: return nil
        }
    }

    /// The direction of a "To display" command; nil for the others.
    var displayDirection: FocusDirection? {
        switch self {
        case .displayLeft: return .left
        case .displayRight: return .right
        case .displayUp: return .up
        case .displayDown: return .down
        default: return nil
        }
    }

    /// Where a half goes on `visible` (the screen without a shown menu bar / Dock), flush to the edges.
    static func half(_ command: WindowCommand, of visible: CGRect) -> CGRect? {
        let w = (visible.width / 2).rounded(), h = (visible.height / 2).rounded()
        switch command {
        case .left: return CGRect(x: visible.minX, y: visible.minY, width: w, height: visible.height)
        case .right:
            return CGRect(x: visible.minX + w, y: visible.minY, width: visible.width - w, height: visible.height)
        case .top: return CGRect(x: visible.minX, y: visible.minY, width: visible.width, height: h)
        case .bottom:
            return CGRect(x: visible.minX, y: visible.minY + h, width: visible.width, height: visible.height - h)
        case .maximize, .fullscreen, .focusLeft, .focusRight, .focusUp, .focusDown, .displayLeft, .displayRight,
            .displayUp, .displayDown:
            return nil
        }
    }

    /// Where HUD Launcher's own window (Settings, fixed size) goes: its size kept, centred in the half (or, for
    /// Maximize, the whole visible frame) and kept on `visible`; nil for commands it cannot take (full screen).
    static func ownWindowFrame(_ command: WindowCommand, current: CGRect, visible: CGRect) -> CGRect? {
        let area: CGRect
        if command == .maximize {
            area = visible
        } else if let half = half(command, of: visible) {
            area = half
        } else {
            return nil
        }
        var x = (area.midX - current.width / 2).rounded(), y = (area.midY - current.height / 2).rounded()
        x = min(max(x, visible.minX), max(visible.minX, visible.maxX - current.width))
        y = min(max(y, visible.minY), max(visible.minY, visible.maxY - current.height))
        return CGRect(x: x, y: y, width: current.width, height: current.height)
    }

    /// Frames within 2 points count as the same (apps round sizes to their own steps).
    static func same(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 2 && abs(a.minY - b.minY) < 2 && abs(a.width - b.width) < 2
            && abs(a.height - b.height) < 2
    }
}

/// Maximize toggles like a title-bar double-click: to the whole visible frame, and back to the frame the window had.
/// What a window had is remembered per window while the app runs.
struct MaximizeMemory {
    struct Entry { var saved: CGRect; var maximized: CGRect }
    private var entries: [AnyHashable: Entry] = [:]

    /// The frame to set for `window` now at `current`, maximizing to `visible`. Call `maximized(_:at:)` with the
    /// frame the window really got, so a later call can tell it is still maximized.
    mutating func target(for window: AnyHashable, current: CGRect, visible: CGRect) -> CGRect {
        if let e = entries[window], WindowCommand.same(current, e.maximized) {
            entries[window] = nil
            return e.saved
        }
        entries[window] = Entry(saved: current, maximized: visible)
        return visible
    }

    /// The frame the window got after maximizing (an app may refuse an exact size).
    mutating func maximized(_ window: AnyHashable, at frame: CGRect) {
        entries[window]?.maximized = frame
    }

    /// Any other move of the window ends the remembered maximize.
    mutating func forget(_ window: AnyHashable) { entries[window] = nil }
}
