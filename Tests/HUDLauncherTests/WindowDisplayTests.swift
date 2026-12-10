import CoreGraphics
import Testing
@testable import HUDLauncherCore

/// "To display" commands: which screen is next that way, and where the window lands on it. Layouts are the user's
/// real ones (AX coordinates: the primary screen's top-left is 0,0; a screen above it has negative y). The AX
/// moves need real windows and are not unit-tested.
@Suite("Window to display")
struct WindowDisplayTests {
    // The author's desk 2026-12-08: the laptop (main) with a 2560x1440 monitor above it, shifted left.
    let laptop = CGRect(x: 0, y: 0, width: 1728, height: 1117)
    let laptopVisible = CGRect(x: 0, y: 32, width: 1728, height: 1085)
    let monitor = CGRect(x: -363, y: -1440, width: 2560, height: 1440)

    func next(_ window: CGRect, _ screens: [CGRect], _ d: FocusDirection) -> CGRect? {
        guard let from = WindowDisplay.screenIndex(of: window, screens: screens) else { return nil }
        return WindowDisplay.neighbor(of: from, window: window, screens: screens, direction: d).map { screens[$0] }
    }

    @Test func monitorAboveTheLaptop() {
        let onLaptop = CGRect(x: 300, y: 385, width: 600, height: 432)
        #expect(next(onLaptop, [laptop, monitor], .up) == monitor)
        let onMonitor = CGRect(x: 81, y: -972, width: 889, height: 573)
        #expect(next(onMonitor, [laptop, monitor], .down) == laptop)
    }

    @Test func nothingThatWayDoesNothing() {
        let onLaptop = CGRect(x: 300, y: 385, width: 600, height: 432)
        #expect(next(onLaptop, [laptop, monitor], .down) == nil)
        #expect(next(onLaptop, [laptop, monitor], .left) == nil)
        #expect(next(onLaptop, [laptop, monitor], .right) == nil)
        #expect(next(CGRect(x: 0, y: -1000, width: 500, height: 400), [laptop, monitor], .up) == nil)
    }

    @Test func sideBySideScreens() {
        let left = CGRect(x: 0, y: 0, width: 2560, height: 1440),
            right = CGRect(x: 2560, y: 200, width: 1728, height: 1117)
        #expect(next(CGRect(x: 100, y: 100, width: 800, height: 600), [left, right], .right) == right)
        #expect(next(CGRect(x: 3000, y: 400, width: 800, height: 600), [left, right], .left) == left)
        #expect(next(CGRect(x: 100, y: 100, width: 800, height: 600), [left, right], .up) == nil)
    }

    @Test func nearestOfTwoScreensThatWay() {
        // Two monitors side by side above the laptop: up goes to the one nearer the window.
        let a = CGRect(x: -1000, y: -1440, width: 1500, height: 1440),
            b = CGRect(x: 500, y: -1440, width: 1500, height: 1440)
        #expect(next(CGRect(x: 0, y: 300, width: 400, height: 300), [laptop, a, b], .up) == a)
        #expect(next(CGRect(x: 1200, y: 300, width: 400, height: 300), [laptop, a, b], .up) == b)
    }

    @Test func sideBySideBeforeDiagonal() {
        // A screen straight to the right and one up-right: right goes to the straight one, even if farther.
        let straight = CGRect(x: 2000, y: 0, width: 1920, height: 1080)
        let upRight = CGRect(x: 1728, y: -1200, width: 1920, height: 1080)
        #expect(
            next(CGRect(x: 1200, y: 100, width: 400, height: 300), [laptop, upRight, straight], .right) == straight)
        // Only a diagonal one: it is taken.
        #expect(next(CGRect(x: 1200, y: 100, width: 400, height: 300), [laptop, upRight], .right) == upRight)
    }

    @Test func aHalfStaysAHalf() {
        let leftHalf = CGRect(x: 0, y: 32, width: 864, height: 1085)
        #expect(
            WindowDisplay.mapped(leftHalf, from: laptopVisible, to: monitor)
                == CGRect(x: -363, y: -1440, width: 1280, height: 1440))
        let back = WindowDisplay.mapped(
            CGRect(x: -363, y: -1440, width: 1280, height: 1440), from: monitor, to: laptopVisible)
        #expect(back == leftHalf)
    }

    @Test func maximizedStaysMaximized() {
        #expect(WindowDisplay.mapped(laptopVisible, from: laptopVisible, to: monitor) == monitor)
        #expect(WindowDisplay.mapped(monitor, from: monitor, to: laptopVisible) == laptopVisible)
    }

    @Test func aFloatingWindowKeepsItsProportions() {
        // Probe 2026-12-08: 300,385 600x432 on the laptop -> 81,-972 889x573 on the monitor, and back exactly.
        let floating = CGRect(x: 300, y: 385, width: 600, height: 432)
        let there = WindowDisplay.mapped(floating, from: laptopVisible, to: monitor)
        #expect(there == CGRect(x: 81, y: -972, width: 889, height: 573))
        #expect(WindowDisplay.mapped(there, from: monitor, to: laptopVisible) == floating)
    }

    @Test func aWindowHangingOverTheEdgeLandsWhollyOnTheTarget() {
        let overhanging = CGRect(x: 1500, y: 900, width: 600, height: 400)  // past the laptop's right and bottom
        let r = WindowDisplay.mapped(overhanging, from: laptopVisible, to: monitor)
        #expect(monitor.contains(r))
    }

    @Test func keptPullsAnOversizedWindowBack() {
        // An app refused to shrink: 1000x800 at the bottom-right corner of a 1728x1085 area.
        let got = CGRect(x: 1200, y: 600, width: 1000, height: 800)
        #expect(WindowDisplay.kept(got, on: laptopVisible) == CGRect(x: 728, y: 317, width: 1000, height: 800))
        let tooBig = CGRect(x: 0, y: 0, width: 3000, height: 2000)
        #expect(WindowDisplay.kept(tooBig, on: laptopVisible) == laptopVisible)
    }

    @Test func ownSettingsKeepsItsSize() {
        let settings = CGRect(x: 414, y: 258, width: 900, height: 632)
        let r = WindowDisplay.movedKeepingSize(settings, from: laptopVisible, to: monitor)
        #expect(r.size == settings.size)
        #expect(monitor.contains(r))
    }

    @Test func screenOfAWindowWhoseCentreIsOffEveryScreen() {
        // Centre in the gap left of the laptop under the monitor: the screen it overlaps most (monitor 400x100
        // against laptop 100x200).
        let w = CGRect(x: -300, y: -100, width: 400, height: 300)
        #expect(WindowDisplay.screenIndex(of: w, screens: [laptop, monitor]) == 1)
        #expect(
            WindowDisplay.screenIndex(of: CGRect(x: 5000, y: 5000, width: 10, height: 10), screens: [laptop, monitor])
                == nil)
    }

    @Test func listShowsDisplayCommands() {
        #expect(CommandList.actionSummary(type: "window", value: "display-up") == "Window: To display up")
        #expect(WindowCommand(rawValue: "display-left")?.displayDirection == .left)
        #expect(WindowCommand.focusLeft.displayDirection == nil)
        #expect(
            WindowCommand.allCases.filter { $0.displayDirection != nil }.map(\.title)
                == ["To display left", "To display right", "To display up", "To display down"])
        #expect(WindowCommand.half(.displayUp, of: monitor) == nil)
    }

    @Test func ourWindowsOpenOnTheDisplayWithThePointer() {
        // AppKit coordinates here (bottom-left origin): the laptop at 0,0, the monitor above it.
        let laptopApp = (
            frame: CGRect(x: 0, y: 0, width: 1728, height: 1117), visible: CGRect(x: 0, y: 0, width: 1728, height: 1085)
        )
        let monitorApp = (
            frame: CGRect(x: -363, y: 1117, width: 2560, height: 1440),
            visible: CGRect(x: -363, y: 1117, width: 2560, height: 1440)
        )
        let size = CGSize(width: 900, height: 632)
        let onMonitor = WindowDisplay.centered(
            size, pointer: CGPoint(x: 500, y: 2000), screens: [laptopApp, monitorApp])
        #expect(onMonitor == CGRect(x: 467, y: 1521, width: 900, height: 632))
        let onLaptop = WindowDisplay.centered(size, pointer: CGPoint(x: 500, y: 300), screens: [laptopApp, monitorApp])
        #expect(onLaptop == CGRect(x: 414, y: 227, width: 900, height: 632))
        // The pointer off every screen (rare): the first screen.
        let lost = WindowDisplay.centered(size, pointer: CGPoint(x: 9000, y: 9000), screens: [laptopApp, monitorApp])
        #expect(lost == onLaptop)
        #expect(WindowDisplay.centered(size, pointer: .zero, screens: []) == nil)
    }
}
