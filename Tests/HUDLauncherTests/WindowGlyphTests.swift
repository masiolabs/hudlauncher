import AppKit
import Testing

@testable import HUDLauncherCore

/// The small pictures of window commands in the HUD say what the command does.
@Suite("Window command pictures")
struct WindowGlyphTests {
    @Test("a display move shows the target screen on the side the window goes (top-left coordinates)")
    func displayMovesPointTheirWay() throws {
        let right = try #require(WindowGlyphView.displayScreens(.displayRight))
        #expect(right.to.minX > right.from.maxX)
        let left = try #require(WindowGlyphView.displayScreens(.displayLeft))
        #expect(left.to.maxX < left.from.minX)
        let up = try #require(WindowGlyphView.displayScreens(.displayUp))
        #expect(up.to.maxY < up.from.minY)
        let down = try #require(WindowGlyphView.displayScreens(.displayDown))
        #expect(down.to.minY > down.from.maxY)
        for s in [right, left, up, down] {
            let bounds = NSRect(x: 0, y: 0, width: 16, height: 12)
            #expect(bounds.contains(s.from) && bounds.contains(s.to))
        }
        #expect(WindowGlyphView.displayScreens(.left) == nil)
    }
}
