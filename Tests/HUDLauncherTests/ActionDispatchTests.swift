import CoreGraphics
import Foundation
import Testing
@testable import HUDLauncherCore

/// Which action type does what, decision-wise: ActionRunner's type switch and how a HUD item runs after the HUD
/// closes (AppController.hudRun). Pure decisions only; nothing is performed.
@Suite("Action dispatch")
struct ActionDispatchTests {
    @Test(
        "each known action type has its own dispatch",
        arguments: [
            ("window", ActionRunner.Dispatch.window),
            ("app", .app),
            ("shell", .shell),
            ("keys", .keys),
        ])
    func knownTypes(type: String, expected: ActionRunner.Dispatch) {
        #expect(ActionRunner.dispatch(for: type) == expected)
    }

    @Test(
        "types are matched exactly: other spellings, case and whitespace are unknown",
        arguments: [
            "", "App", "KEYS", " shell", "shell ", "windows", "key", "open", "command",
        ])
    func unknownTypes(type: String) {
        #expect(ActionRunner.dispatch(for: type) == .unknown)
    }

    @Test("every type the Command list groups is dispatched")
    func groupedTypesAreDispatched() {
        for group in CommandList.groupOrder {
            #expect(ActionRunner.dispatch(for: group.type) != .unknown, "type \(group.type)")
        }
    }

    @Test(
        "a HUD item of type keys runs after the focus delay; every other type at once on the previous app",
        arguments: [
            ("keys", AppController.HUDRun.afterFocusDelay),
            ("app", .atOnceOnPreviousApp),
            ("shell", .atOnceOnPreviousApp),
            ("window", .atOnceOnPreviousApp),
            ("unknown", .atOnceOnPreviousApp),
            ("Keys", .atOnceOnPreviousApp),
        ])
    func hudRun(type: String, expected: AppController.HUDRun) {
        let item = HUDCommand(key: "k", label: "L", type: type, value: "v")
        #expect(AppController.hudRun(for: item) == expected)
    }

    @Test("a global command fires as an item carrying its label, type and value")
    func globalCommandAsItem() {
        let cmd = GlobalKey(trigger: "cmd+shift+k", label: "Note", type: "shell", value: "echo hi")
        let item = BindingMatcher.hudCommand(from: cmd)
        #expect(item.label == "Note")
        #expect(item.type == "shell")
        #expect(item.value == "echo hi")
        #expect(item.key == "")
        #expect(ActionRunner.dispatch(for: item.type) == .shell)
    }

    @Test("end to end: a HUD item key closes the HUD and executes the item, which then runs by its type")
    func hudItemDecisionThenRun() {
        let keysItem = HUDCommand(key: "c", label: "Copy", type: "keys", value: "cmd+c")
        let shellItem = HUDCommand(key: "x", label: "Echo", type: "shell", value: "echo")
        let armed = BindingRules.arm(triggers: ["opt+s"], globalCommands: [], items: [keysItem, shellItem])
        var m = BindingMatcher()
        m.triggers = armed.triggers
        m.hudItems = armed.hudItems

        #expect(m.handle(.keyDown(code: 1, isRepeat: false, flags: .maskAlternate)).action == .showHUD)  // opt+s
        let d = m.handle(.keyDown(code: 8, isRepeat: false, flags: []))  // c
        #expect(d.swallow && d.action == .runHUDCommand(keysItem))
        #expect(!m.isHUDOpen)
        #expect(AppController.hudRun(for: keysItem) == .afterFocusDelay)

        _ = m.handle(.keyDown(code: 1, isRepeat: false, flags: .maskAlternate))
        #expect(m.handle(.keyDown(code: 7, isRepeat: false, flags: [])).action == .runHUDCommand(shellItem))  // x
        #expect(AppController.hudRun(for: shellItem) == .atOnceOnPreviousApp)
    }
}
