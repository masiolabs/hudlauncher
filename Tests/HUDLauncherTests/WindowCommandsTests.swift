import CoreGraphics
import Testing
@testable import HUDLauncherCore

/// Window commands' geometry and the Maximize toggle. The Accessibility calls need real windows and are not
/// unit-tested.
@Suite("Window commands")
struct WindowCommandsTests {
    let screen = CGRect(x: 0, y: 0, width: 2560, height: 1440)

    @Test func halvesFillTheVisibleFrameEdgeToEdge() {
        #expect(WindowCommand.half(.left, of: screen) == CGRect(x: 0, y: 0, width: 1280, height: 1440))
        #expect(WindowCommand.half(.right, of: screen) == CGRect(x: 1280, y: 0, width: 1280, height: 1440))
        #expect(WindowCommand.half(.top, of: screen) == CGRect(x: 0, y: 0, width: 2560, height: 720))
        #expect(WindowCommand.half(.bottom, of: screen) == CGRect(x: 0, y: 720, width: 2560, height: 720))
        #expect(WindowCommand.half(.maximize, of: screen) == nil)
    }

    @Test func halvesOfAVisibleFrameBelowTheMenuBarOnASecondScreen() {
        let visible = CGRect(x: 2560, y: 25, width: 1511, height: 957)
        #expect(WindowCommand.half(.left, of: visible) == CGRect(x: 2560, y: 25, width: 756, height: 957))
        #expect(WindowCommand.half(.right, of: visible) == CGRect(x: 3316, y: 25, width: 755, height: 957))
        #expect(WindowCommand.half(.bottom, of: visible) == CGRect(x: 2560, y: 504, width: 1511, height: 478))
    }

    @Test func maximizeTogglesBackToTheFormerFrame() {
        var memory = MaximizeMemory()
        let small = CGRect(x: 300, y: 200, width: 800, height: 600)
        let first = memory.target(for: "w1", current: small, visible: screen)
        #expect(first == screen)
        memory.maximized("w1", at: screen)
        let second = memory.target(for: "w1", current: screen, visible: screen)
        #expect(second == small)
    }

    @Test func maximizeAfterTheWindowWasMovedMaximizesAgain() {
        var memory = MaximizeMemory()
        let small = CGRect(x: 300, y: 200, width: 800, height: 600)
        _ = memory.target(for: "w1", current: small, visible: screen)
        memory.maximized("w1", at: screen)
        // The user dragged it elsewhere: the next Maximize maximizes, remembering the new place.
        let moved = CGRect(x: 100, y: 100, width: 900, height: 700)
        let again = memory.target(for: "w1", current: moved, visible: screen)
        #expect(again == screen)
        memory.maximized("w1", at: screen)
        let back = memory.target(for: "w1", current: screen, visible: screen)
        #expect(back == moved)
    }

    @Test func aWindowThatCannotTakeTheExactSizeStillToggles() {
        var memory = MaximizeMemory()
        let small = CGRect(x: 300, y: 200, width: 800, height: 600)
        _ = memory.target(for: "w1", current: small, visible: screen)
        let got = CGRect(x: 0, y: 0, width: 2555, height: 1435)  // a terminal rounds to its cell size
        memory.maximized("w1", at: got)
        let back = memory.target(for: "w1", current: got, visible: screen)
        #expect(back == small)
    }

    @Test func windowsAreRememberedApart() {
        var memory = MaximizeMemory()
        let a = CGRect(x: 10, y: 10, width: 500, height: 400), b = CGRect(x: 600, y: 10, width: 500, height: 400)
        _ = memory.target(for: "a", current: a, visible: screen); memory.maximized("a", at: screen)
        _ = memory.target(for: "b", current: b, visible: screen); memory.maximized("b", at: screen)
        let backA = memory.target(for: "a", current: screen, visible: screen)
        let backB = memory.target(for: "b", current: screen, visible: screen)
        #expect(backA == a)
        #expect(backB == b)
    }

    @Test func listShowsWindowCommands() {
        #expect(CommandList.actionSummary(type: "window", value: "left") == "Window: Left half")
        #expect(CommandList.actionSummary(type: "window", value: "fullscreen") == "Window: Full screen")
        let items = [
            HUDCommand(key: "h", label: "Left", type: "window", value: "left"),
            HUDCommand(key: "t", label: "Terminal", type: "app", value: "Terminal"),
        ]
        let groups = CommandList.groups(items: items)
        #expect(groups.map { $0.title } == ["Apps", "Windows"])
    }

    @Test func ownWindowKeepsItsSizeCentredInTheTarget() {
        let visible = CGRect(x: 0, y: 25, width: 2560, height: 1415)
        let settings = CGRect(x: 800, y: 400, width: 900, height: 600)
        #expect(
            WindowCommand.ownWindowFrame(.left, current: settings, visible: visible)
                == CGRect(x: 190, y: 433, width: 900, height: 600))
        #expect(
            WindowCommand.ownWindowFrame(.bottom, current: settings, visible: visible)
                == CGRect(x: 830, y: 787, width: 900, height: 600))
        #expect(
            WindowCommand.ownWindowFrame(.maximize, current: settings, visible: visible)
                == CGRect(x: 830, y: 433, width: 900, height: 600))
        #expect(WindowCommand.ownWindowFrame(.fullscreen, current: settings, visible: visible) == nil)
        // A window larger than the half stays on the screen.
        let small = CGRect(x: 0, y: 0, width: 800, height: 600)
        #expect(
            WindowCommand.ownWindowFrame(.left, current: CGRect(x: 0, y: 0, width: 900, height: 600), visible: small)?
                .minX == 0)
    }

    @Test("the Window form's groups hold every command once: place, then focus, then display")
    func pickerGroups() {
        let all = WindowCommand.pickerGroups.flatMap { $0 }
        #expect(all.count == WindowCommand.allCases.count)
        #expect(Set(all) == Set(WindowCommand.allCases))
        #expect(WindowCommand.pickerGroups[0].contains(.maximize))
        #expect(WindowCommand.pickerGroups[1].allSatisfy { $0.focusDirection != nil })
        #expect(WindowCommand.pickerGroups[2] == [.displayLeft, .displayRight, .displayUp, .displayDown])
    }
}
