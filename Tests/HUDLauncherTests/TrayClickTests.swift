import Testing
@testable import HUDLauncherCore

/// What a click on the menu-bar icon does.
@Suite("Tray click")
struct TrayClickTests {
    typealias W = TrayClick.Window

    @Test func menuWithNoWindowOpen() {
        #expect(TrayClick.decide([]) == .showMenu)
    }

    @Test func menuWhenAWindowIsSeenHere() {
        #expect(TrayClick.decide([W(onActiveSpace: true, minimized: false)]) == .showMenu)
        #expect(
            TrayClick.decide([W(onActiveSpace: false, minimized: false), W(onActiveSpace: true, minimized: false)])
                == .showMenu)
    }

    @Test func bringsTheFrontWindowFromAnotherSpace() {
        #expect(TrayClick.decide([W(onActiveSpace: false, minimized: false)]) == .bringForward(0))
        #expect(
            TrayClick.decide([W(onActiveSpace: false, minimized: false), W(onActiveSpace: false, minimized: true)])
                == .bringForward(0))
    }

    @Test func bringsAMinimizedWindowBack() {
        #expect(TrayClick.decide([W(onActiveSpace: true, minimized: true)]) == .bringForward(0))
    }
}
