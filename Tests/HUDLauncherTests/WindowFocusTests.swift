import CoreGraphics
import Testing
@testable import HUDLauncherCore

/// Focus by direction: which window the selection picks, on 2560x1440 layouts. The AX raise needs real windows
/// and is not unit-tested.
@Suite("Window focus")
struct WindowFocusTests {
    typealias C = WindowFocus.Candidate
    let tl = CGRect(x: 0, y: 0, width: 1280, height: 720), tr = CGRect(x: 1280, y: 0, width: 1280, height: 720)
    let bl = CGRect(x: 0, y: 720, width: 1280, height: 720), br = CGRect(x: 1280, y: 720, width: 1280, height: 720)
    let left = CGRect(x: 0, y: 0, width: 1280, height: 1440), right = CGRect(x: 1280, y: 0, width: 1280, height: 1440)
    let whole = CGRect(x: 0, y: 0, width: 2560, height: 1440)

    func pick(_ current: CGRect, _ windows: [CGRect], _ d: FocusDirection) -> CGRect? {
        WindowFocus.pick(from: current, windows: windows.map { C(frame: $0) }, direction: d).map { windows[$0] }
    }

    @Test func straightNeighborWinsInAGrid() {
        // from top-left: right -> top-right (not bottom-right), down -> bottom-left
        #expect(pick(tl, [br, tr, bl], .right) == tr)
        #expect(pick(tl, [br, tr, bl], .down) == bl)
        #expect(pick(br, [tl, tr, bl], .up) == tr)
        #expect(pick(br, [tl, tr, bl], .left) == bl)
    }

    @Test func halvesBothWays() {
        #expect(pick(right, [left], .left) == left)
        #expect(pick(left, [right], .right) == right)
    }

    @Test func diagonalWhenNothingStraight() {
        // Slack bottom-left, terminal top-right, nothing bottom-right: right from Slack -> the terminal
        #expect(pick(bl, [tl, tr], .right) == tr)
        // Firefox top-left, Slack bottom-right, nothing bottom-left: down from Firefox -> Slack
        #expect(pick(tl, [br, tr], .down) == br)
    }

    @Test func diagonalOnlyPastTheEdge() {
        // Firefox full height on the left, Telegram top-right, Slack bottom-right: up/down from Firefox -> nothing
        // (it already spans the screen; Telegram's centre is higher than Firefox's, but not above its top edge)
        #expect(pick(left, [tr, br], .up) == nil)
        #expect(pick(left, [tr, br], .down) == nil)
        // and from Telegram up: nothing either
        #expect(pick(tr, [left, br], .up) == nil)
        // right from Firefox still goes straight to one of them
        #expect(pick(left, [tr, br], .right) == tr)
    }

    @Test func straightBeatsANearerDiagonal() {
        // right full height, two windows on the left: left from the right one -> one of them straight (they overlap)
        let got = pick(right, [bl, tl], .left)
        #expect(got == bl)  // equal scores: the one nearer the front
    }

    @Test func nothingThatWayDoesNothing() {
        #expect(pick(right, [left], .right) == nil)
        #expect(pick(tr, [tl, bl, br], .up) == nil)
    }

    @Test func coveredWindowsAreSkipped() {
        // a big window lies behind two halves: left from the right half -> the left half, not the big one
        #expect(pick(right, [left, whole], .left) == left)
        // a window whose centre is covered by the one in front of it does not count
        let small = CGRect(x: 200, y: 400, width: 600, height: 400)
        #expect(pick(right, [left, small], .left) == left)
    }

    @Test func windowsUnderTheCurrentOneAreSkipped() {
        // a maximized window in front: the halves under it are not reachable by direction
        #expect(pick(whole, [left, right], .left) == nil)
        #expect(pick(whole, [left, right], .right) == nil)
        // a stack of maximized windows: nothing by direction
        #expect(pick(whole, [whole, whole], .right) == nil)
    }

    @Test func twoWindowsInOneCellShowTheFrontOne() {
        // Slack placed exactly over Telegram in the bottom-right cell: from top-right, down -> the front one only
        #expect(WindowFocus.pick(from: tr, windows: [C(frame: br), C(frame: br)], direction: .down) == 0)
    }

    @Test func aWindowJustBesideButNotPastTheCenterDoesNotCount() {
        // a window whose centre is only 5 points to the right is not "to the right"
        let nearly = CGRect(x: 5, y: 0, width: 1280, height: 1440)
        #expect(pick(left, [nearly], .right) == nil)
    }

    @Test func listShowsFocusCommands() {
        #expect(CommandList.actionSummary(type: "window", value: "focus-left") == "Window: Focus left")
        #expect(WindowCommand(rawValue: "focus-down")?.focusDirection == .down)
        #expect(WindowCommand.left.focusDirection == nil)
        #expect(
            WindowCommand.allCases.filter { $0.focusDirection != nil }.map(\.title)
                == ["Focus left", "Focus right", "Focus up", "Focus down"])
        #expect(WindowCommand.half(.focusLeft, of: whole) == nil)
    }
}
