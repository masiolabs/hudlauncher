import CoreGraphics
import Foundation
import Testing
@testable import HUDLauncherCore

/// KeyInterceptor's decision logic (BindingMatcher), fed plain event values. No event tap, no UI.
@Suite("KeyInterceptor decisions (BindingMatcher)")
struct BindingMatcherTests {
    // Physical key codes (ANSI).
    static let s: Int64 = 1, t: Int64 = 17, k: Int64 = 40, a: Int64 = 0, x: Int64 = 7
    static let esc: Int64 = 53, left: Int64 = 123, unknownKey: Int64 = 52

    static let terminal = HUDCommand(key: "t", label: "Terminal", type: "app", value: "Terminal")
    static let back = GlobalKey(trigger: "btn4", label: "Back", type: "keys", value: "cmd+[")
    static let note = GlobalKey(trigger: "cmd+shift+k", label: "Note", type: "shell", value: "echo")

    static func asItem(_ c: GlobalKey) -> HUDCommand {
        HUDCommand(key: "", label: c.label, type: c.type, value: c.value)
    }

    /// Triggers opt+s and btn5, HUD item "t", global commands btn4 and cmd+shift+k (parsed as is,
    /// without BindingRules; `armed` below goes through the rules like KeyInterceptor.updateConfig).
    func make(
        triggers: [String] = ["opt+s", "btn5"],
        items: [HUDCommand] = [terminal], commands: [GlobalKey] = [back, note]
    ) -> BindingMatcher {
        var m = BindingMatcher()
        m.triggers = triggers.compactMap { Hotkey($0) }
        m.globalCommands = commands.compactMap { cmd in Hotkey(cmd.trigger).map { ($0, cmd) } }
        m.hudItems = items.compactMap { item in Hotkey(item.key).map { ($0, item) } }
        return m
    }

    /// Mirrors KeyInterceptor.updateConfig: only what BindingRules.arm arms.
    func armed(
        triggers: [String] = ["opt+s", "btn5"],
        items: [HUDCommand] = [terminal], commands: [GlobalKey] = [back, note]
    ) -> BindingMatcher {
        let a = BindingRules.arm(triggers: triggers, globalCommands: commands, items: items)
        var m = BindingMatcher()
        m.triggers = a.triggers
        m.globalCommands = a.globalCommands
        m.hudItems = a.hudItems
        return m
    }

    func down(
        _ m: inout BindingMatcher, _ code: Int64, _ flags: CGEventFlags = [], repeat isRepeat: Bool = false
    ) -> BindingMatcher.Decision {
        m.handle(.keyDown(code: code, isRepeat: isRepeat, flags: flags))
    }
    func up(_ m: inout BindingMatcher, _ code: Int64) -> Bool { m.handle(.keyUp(code: code)).swallow }
    func mdown(_ m: inout BindingMatcher, _ button: Int64, _ flags: CGEventFlags = []) -> BindingMatcher.Decision {
        m.handle(.mouseDown(button: button, flags: flags))
    }
    func mup(_ m: inout BindingMatcher, _ button: Int64) -> Bool { m.handle(.mouseUp(button: button)).swallow }

    // MARK: - Keyboard trigger and modal mode

    @Test("trigger opens modal; its keyUp is swallowed")
    func triggerOpensModal() {
        var m = make()
        let d = down(&m, Self.s, .maskAlternate)
        #expect(d.swallow && d.action == .showHUD)
        #expect(m.isHUDOpen)
        #expect(up(&m, Self.s))
        #expect(!up(&m, Self.s))  // a second up has nothing left to swallow
    }

    @Test("trigger without its modifiers passes through")
    func plainKeyPasses() {
        var m = make()
        let d = down(&m, Self.s)
        #expect(!d.swallow && d.action == nil)
        #expect(!m.isHUDOpen)
        #expect(!up(&m, Self.s))
    }

    @Test("Esc exits modal, with or without modifiers")
    func escExits() {
        for flags: CGEventFlags in [[], .maskCommand, [.maskShift, .maskAlternate]] {
            var m = make()
            m.isHUDOpen = true
            let d = down(&m, Self.esc, flags)
            #expect(d.swallow && d.action == .closeHUD)
            #expect(!m.isHUDOpen)
            #expect(up(&m, Self.esc))
        }
    }

    @Test("trigger again exits modal")
    func triggerAgainExits() {
        var m = make()
        _ = down(&m, Self.s, .maskAlternate)
        _ = up(&m, Self.s)
        let d = down(&m, Self.s, .maskAlternate)
        #expect(d.swallow && d.action == .closeHUD)
        #expect(!m.isHUDOpen)
        #expect(up(&m, Self.s))
    }

    @Test("HUD item key executes the item and exits modal")
    func hudItemExecutes() {
        var m = make()
        m.isHUDOpen = true
        let d = down(&m, Self.t)
        #expect(d.swallow && d.action == .runHUDCommand(Self.terminal))
        #expect(!m.isHUDOpen)
        #expect(up(&m, Self.t))
    }

    @Test("HUD item key with extra modifiers does not match; still swallowed in modal")
    func hudItemNeedsExactModifiers() {
        var m = make()
        m.isHUDOpen = true
        let d = down(&m, Self.t, .maskCommand)
        #expect(d.swallow && d.action == nil)
        #expect(m.isHUDOpen)
    }

    @Test("HUD item keys do nothing outside modal")
    func hudItemOutsideModal() {
        var m = make()
        let d = down(&m, Self.t)
        #expect(!d.swallow && d.action == nil)
    }

    @Test("any other key in modal is swallowed without action, including unknown key codes")
    func modalSwallowsEverythingElse() {
        var m = make()
        m.isHUDOpen = true
        for code in [Self.a, Self.x, Self.left, Self.unknownKey] {
            let d = down(&m, code)
            #expect(d.swallow && d.action == nil)
            #expect(m.isHUDOpen)
            #expect(up(&m, code))
        }
    }

    @Test("global keyboard command fires outside modal")
    func globalCommandFires() {
        var m = make()
        let d = down(&m, Self.k, [.maskCommand, .maskShift])
        #expect(d.swallow && d.action == .runGlobalKey(Self.asItem(Self.note)))
        #expect(!m.isHUDOpen)
        #expect(up(&m, Self.k))
    }

    @Test("global keyboard command does not fire in modal (swallowed, no action)")
    func globalCommandNotInModal() {
        var m = make()
        m.isHUDOpen = true
        let d = down(&m, Self.k, [.maskCommand, .maskShift])
        #expect(d.swallow && d.action == nil)
        #expect(m.isHUDOpen)
    }

    @Test("auto-repeat of the trigger is swallowed without action and does not open modal")
    func triggerRepeat() {
        var m = make()
        let d = down(&m, Self.s, .maskAlternate, repeat: true)
        #expect(d.swallow && d.action == nil)
        #expect(!m.isHUDOpen)
        #expect(!up(&m, Self.s))  // its first press was not seen here, so it reached the app: so does its up
    }

    @Test("held trigger: first press opens, repeats in modal are swallowed and do not close it")
    func heldTrigger() {
        var m = make()
        #expect(down(&m, Self.s, .maskAlternate).action == .showHUD)
        for _ in 0..<3 {
            let d = down(&m, Self.s, .maskAlternate, repeat: true)
            #expect(d.swallow && d.action == nil)
            #expect(m.isHUDOpen)
        }
        #expect(up(&m, Self.s))
    }

    @Test("auto-repeat of a global command is swallowed without action")
    func commandRepeat() {
        var m = make()
        let d = down(&m, Self.k, [.maskCommand, .maskShift], repeat: true)
        #expect(d.swallow && d.action == nil)
    }

    @Test("auto-repeat of Esc / HUD item in modal is swallowed and does not act")
    func modalRepeat() {
        var m = make()
        m.isHUDOpen = true
        for code in [Self.esc, Self.t] {
            let d = down(&m, code, repeat: true)
            #expect(d.swallow && d.action == nil)
            #expect(m.isHUDOpen)
        }
    }

    @Test("keyUp of a key that was not swallowed passes")
    func unrelatedKeyUpPasses() {
        var m = make()
        #expect(!up(&m, Self.a))
        _ = down(&m, Self.s, .maskAlternate)  // opens modal, swallows s
        #expect(!up(&m, Self.a))  // a was pressed before the HUD: its up passes
        #expect(up(&m, Self.s))
    }

    @Test("a key held before the HUD opened: its repeats are swallowed, its keyUp reaches the app")
    func heldKeyUpPassesAfterModalRepeats() {
        var m = make()
        #expect(!down(&m, Self.a).swallow)  // a held down in the app in front
        _ = down(&m, Self.s, .maskAlternate)  // trigger opens the HUD
        for _ in 0..<3 { #expect(down(&m, Self.a, repeat: true).swallow) }
        #expect(!up(&m, Self.a))  // the app must see a released, or it stays stuck
    }

    @Test("a stale swallowed entry is dropped when the same key is later passed")
    func staleKeyEntryDropped() {
        var m = make()
        _ = down(&m, Self.s, .maskAlternate)  // swallowed, up never seen
        m.isHUDOpen = false  // e.g. checkHealth self-heal
        let d = down(&m, Self.s)  // plain s: not ours
        #expect(!d.swallow)
        #expect(!up(&m, Self.s))  // its up must reach the app
    }

    @Test("unknown key code outside modal passes")
    func unknownKeyPasses() {
        var m = make()
        #expect(!down(&m, Self.unknownKey).swallow)
    }

    @Test("arrow trigger matches although macOS sets fn on arrows")
    func arrowTriggerIgnoresFn() {
        var m = make(triggers: ["cmd+left"])
        let d = down(&m, Self.left, [.maskCommand, .maskSecondaryFn, .maskNumericPad])
        #expect(d.swallow && d.action == .showHUD)
    }

    @Test("no trigger configured: nothing opens the modal")
    func noTrigger() {
        var m = armed(triggers: ["opt+s+k"])  // unparsable -> not armed
        #expect(m.triggers.isEmpty)
        #expect(!down(&m, Self.s, .maskAlternate).swallow)
        #expect(mdown(&m, 4) == (false, nil))
    }

    /// In modal a trigger closes the HUD even if a HUD item is bound to the same combination, and Esc
    /// always closes it: the rules never arm an item bound to "esc" or to a trigger.
    @Test("modal precedence: trigger and Esc close the HUD; items on esc or a trigger are not armed")
    func modalPrecedence() {
        let escItem = HUDCommand(key: "esc", label: "E", type: "app", value: "E")
        let trigItem = HUDCommand(key: "opt+s", label: "S", type: "app", value: "S")
        var m = armed(items: [escItem, trigItem, Self.terminal])
        #expect(m.hudItems.map { $0.1 } == [Self.terminal])
        m.isHUDOpen = true
        #expect(down(&m, Self.esc).action == .closeHUD)
        m.isHUDOpen = true
        #expect(down(&m, Self.s, .maskAlternate).action == .closeHUD)
        // Even if such an item reached the matcher, the trigger is checked first.
        var raw = make(items: [trigItem])
        raw.isHUDOpen = true
        #expect(down(&raw, Self.s, .maskAlternate).action == .closeHUD)
    }

    /// CURRENT BEHAVIOUR: outside modal the trigger wins over a global command bound to the same keys.
    @Test("CURRENT BEHAVIOUR: trigger wins over a global command with the same keys")
    func triggerBeatsCommand() {
        let clash = GlobalKey(trigger: "alt+s", label: "Clash", type: "shell", value: "x")
        var m = make(commands: [clash])
        #expect(down(&m, Self.s, .maskAlternate).action == .showHUD)
    }

    // MARK: - Recording

    @Test("recording: no binding fires, a configured trigger or command is recorded instead")
    func recordingBlocksBindings() {
        var m = make()
        _ = m.startRecording(id: 1, at: Date(), refusal: BindingRules.triggerRefusal)
        #expect(m.handle(.keyDown(code: Self.s, isRepeat: false, flags: .maskAlternate)) == (true, nil))
        #expect(m.recordEvent?.event == .recorded(Hotkey("opt+s")!))
        #expect(!m.isHUDOpen)
        _ = m.startRecording(id: 2, at: Date(), refusal: BindingRules.triggerRefusal)
        #expect(m.handle(.mouseDown(button: 3, flags: [])) == (true, nil))  // btn4 = global command
        #expect(m.recordEvent?.event == .recorded(Hotkey("btn4")!))
        _ = m.startRecording(id: 3, at: Date(), refusal: BindingRules.triggerRefusal)
        m.isHUDOpen = true
        #expect(m.handle(.keyDown(code: Self.t, isRepeat: false, flags: [])) == (true, nil))  // HUD item t
        #expect(m.recordEvent?.event == .refused(Hotkey("t")!, BindingRules.reasonPlainKey))
        #expect(m.isHUDOpen && m.isRecording)
        #expect(m.handle(.other) == (false, nil))
    }

    @Test("a key swallowed before recording started still has its up swallowed")
    func recordingKeepsEarlierSwallowedUp() {
        var m = make()
        _ = down(&m, Self.s, .maskAlternate)
        _ = m.startRecording(id: 1, at: Date(), refusal: BindingRules.triggerRefusal)
        #expect(up(&m, Self.s))
        #expect(!m.swallowedKeys.contains(Self.s))
    }

    @Test("fallback path: acts like a non-repeat press; nil while recording or not ours")
    func fallback() {
        var m = make()
        #expect(m.handleFallback(Hotkey("opt+s")!) == .showHUD)
        #expect(m.isHUDOpen)
        #expect(m.handleFallback(Hotkey("t")!) == .runHUDCommand(Self.terminal))
        #expect(!m.isHUDOpen)
        #expect(m.handleFallback(Hotkey("cmd+shift+k")!) == .runGlobalKey(Self.asItem(Self.note)))
        #expect(m.handleFallback(Hotkey("a")!) == nil)
        _ = m.startRecording(id: 1, at: Date(), refusal: BindingRules.triggerRefusal)
        #expect(m.handleFallback(Hotkey("opt+s")!) == nil)
        #expect(!m.isHUDOpen)
        #expect(m.isRecording)
        // The fallback path never records swallowed keys.
        #expect(m.swallowedKeys.isEmpty)
    }

    @Test("flagsChanged (other) always passes, even in modal")
    func otherPasses() {
        var m = make()
        m.isHUDOpen = true
        #expect(m.handle(.other) == (false, nil))
    }

    // MARK: - Mouse

    @Test("mouse trigger toggles modal; its up is swallowed")
    func mouseTriggerToggles() {
        var m = make()  // btn5 == button number 4
        let open = mdown(&m, 4)
        #expect(open.swallow && open.action == .showHUD)
        #expect(m.isHUDOpen)
        #expect(mup(&m, 4))
        let close = mdown(&m, 4)
        #expect(close.swallow && close.action == .closeHUD)
        #expect(!m.isHUDOpen)
        #expect(mup(&m, 4))
        #expect(!mup(&m, 4))
    }

    @Test("mouse trigger with modifiers held does not match")
    func mouseTriggerWithModifiers() {
        var m = make()
        #expect(mdown(&m, 4, .maskCommand) == (false, nil))
        #expect(!mup(&m, 4))
    }

    @Test("mouse trigger with modifiers configured")
    func mouseTriggerConfiguredWithModifiers() {
        var m = make(triggers: ["opt+s", "cmd+btn5"])
        #expect(mdown(&m, 4) == (false, nil))
        #expect(mdown(&m, 4, .maskCommand) == (true, .showHUD))
    }

    @Test("left and right buttons (0, 1) always pass, even if configured as triggers")
    func lowButtonsPass() {
        var m = make(
            triggers: ["opt+s", "btn1"], commands: [GlobalKey(trigger: "btn2", label: "R", type: "app", value: "R")])
        #expect(mdown(&m, 0) == (false, nil))
        #expect(mdown(&m, 1) == (false, nil))
        #expect(!mup(&m, 0) && !mup(&m, 1))
    }

    @Test("middle button (2, btn3) can be the trigger")
    func middleButtonCanTrigger() {
        var m = make(triggers: ["opt+s", "btn3"])
        #expect(mdown(&m, 2) == (true, .showHUD))
    }

    @Test("global mouse command fires outside modal; its up is swallowed")
    func mouseCommandFires() {
        var m = make()  // btn4 == button number 3
        let d = mdown(&m, 3)
        #expect(d.swallow && d.action == .runGlobalKey(Self.asItem(Self.back)))
        #expect(!m.isHUDOpen)
        #expect(mup(&m, 3))
    }

    @Test("in modal a global mouse command is swallowed and does not run")
    func mouseCommandInModalPasses() {
        var m = make()
        m.isHUDOpen = true
        #expect(mdown(&m, 3) == (true, nil))
        #expect(m.isHUDOpen)
        #expect(mup(&m, 3))
    }

    @Test("modal blocks global mouse commands; a HUD item on the same button runs instead")
    func modalBlocksGlobalMouse() {
        var m = make()
        m.isHUDOpen = true
        #expect(mdown(&m, 3) == (true, nil))  // btn4 = global command Back: blocked
        #expect(m.isHUDOpen)
        #expect(mup(&m, 3))
        #expect(mdown(&m, 6) == (true, nil))  // unbound btn7: swallowed too
        #expect(mup(&m, 6))
        #expect(mdown(&m, 0) == (false, nil))  // left click still reaches the HUD
        let item = HUDCommand(key: "btn4", label: "Fwd", type: "app", value: "F")
        var w = make(items: [item])
        w.isHUDOpen = true
        #expect(mdown(&w, 3) == (true, .runHUDCommand(item)))
        #expect(!w.isHUDOpen)
        #expect(mup(&w, 3))
        // Outside modal the same button is the global command again.
        #expect(mdown(&w, 3) == (true, .runGlobalKey(Self.asItem(Self.back))))
    }

    @Test("unconfigured extra button passes; mouseUp of a not-swallowed button passes")
    func unconfiguredButtonPasses() {
        var m = make()
        #expect(mdown(&m, 6) == (false, nil))
        #expect(!mup(&m, 6))
    }

    @Test("a stale swallowed button is cleared by the next passed down")
    func staleButtonEntryCleared() {
        var m = make()
        _ = mdown(&m, 4)  // swallowed, up never seen
        m.triggers = [Hotkey("opt+s")!]  // config changed meanwhile
        m.isHUDOpen = false  // and the HUD closed (checkHealth self-heal)
        #expect(mdown(&m, 4) == (false, nil))
        #expect(!mup(&m, 4))
    }

    @Test("no mouse trigger configured: buttons pass")
    func noMouseTrigger() {
        var m = make(triggers: ["opt+s"], commands: [])
        #expect(mdown(&m, 4) == (false, nil))
    }

    // MARK: - Any trigger, lone right command

    static let f13: Int64 = 105, c: Int64 = 8
    static let rcmd: Int64 = 54, lcmd: Int64 = 55, ropt: Int64 = 61
    /// Raw flags: the modifier mask (cmd 0x100000, opt 0x80000) plus the device side bit; 0x100 is the
    /// non-coalesced bit a real event carries.
    static let rcmdDown: UInt64 = 0x10_0000 | 0x10 | 0x100
    static let lcmdDown: UInt64 = 0x10_0000 | 0x08 | 0x100
    static let bothCmdDown: UInt64 = 0x10_0000 | 0x18 | 0x100
    static let roptDown: UInt64 = 0x8_0000 | 0x40 | 0x100
    static let noFlags: UInt64 = 0x100

    func flags(_ m: inout BindingMatcher, _ code: Int64, _ raw: UInt64) -> BindingMatcher.Decision {
        m.handle(.flagsChanged(code: code, flags: raw))
    }
    /// Press and release a lone modifier; the action of the release (the press must never act or swallow).
    func lone(_ m: inout BindingMatcher, _ code: Int64, _ downFlags: UInt64) -> BindingAction? {
        let d = flags(&m, code, downFlags)
        #expect(d == (false, nil))
        let u = flags(&m, code, Self.noFlags)
        #expect(!u.swallow)
        return u.action
    }

    @Test("any trigger opens the HUD and any trigger closes it")
    func anyTriggerTogglesHUD() {
        var m = make(triggers: ["opt+s", "btn5", "f13", "rcmd"])
        #expect(down(&m, Self.s, .maskAlternate) == (true, .showHUD))
        #expect(up(&m, Self.s))
        #expect(mdown(&m, 4) == (true, .closeHUD))  // btn5 closes
        #expect(mup(&m, 4))
        #expect(mdown(&m, 4) == (true, .showHUD))  // btn5 opens
        #expect(mup(&m, 4))
        #expect(down(&m, Self.f13) == (true, .closeHUD))  // f13 closes
        #expect(up(&m, Self.f13))
        #expect(down(&m, Self.f13) == (true, .showHUD))
        #expect(up(&m, Self.f13))
        #expect(lone(&m, Self.rcmd, Self.rcmdDown) == .closeHUD)  // lone right command closes
        #expect(!m.isHUDOpen)
        #expect(lone(&m, Self.rcmd, Self.rcmdDown) == .showHUD)
        #expect(down(&m, Self.s, .maskAlternate) == (true, .closeHUD))
        #expect(!m.isHUDOpen)
    }

    @Test("lone right command fires on release, only if nothing happened while it was held")
    func loneRightCommand() {
        var m = make(triggers: ["rcmd"])
        // Alone: fires on the release, never on the press; flagsChanged is never swallowed.
        #expect(flags(&m, Self.rcmd, Self.rcmdDown) == (false, nil))
        #expect(!m.isHUDOpen)
        #expect(flags(&m, Self.rcmd, Self.noFlags) == (false, .showHUD))
        #expect(m.isHUDOpen)
        m.isHUDOpen = false

        // ⌘C typed in between: no fire, and ⌘C passes.
        _ = flags(&m, Self.rcmd, Self.rcmdDown)
        #expect(down(&m, Self.c, .maskCommand) == (false, nil))
        #expect(!up(&m, Self.c))
        #expect(flags(&m, Self.rcmd, Self.noFlags) == (false, nil))
        #expect(!m.isHUDOpen)

        // A click, a scroll or an extra mouse button in between: no fire.
        for event: BindingMatcher.Event in [.click, .scroll, .mouseDown(button: 6, flags: .maskCommand)] {
            _ = flags(&m, Self.rcmd, Self.rcmdDown)
            _ = m.handle(event)
            #expect(flags(&m, Self.rcmd, Self.noFlags) == (false, nil))
            #expect(!m.isHUDOpen)
        }

        // Left command held, then right: no fire whichever is released first.
        _ = flags(&m, Self.lcmd, Self.lcmdDown)
        _ = flags(&m, Self.rcmd, Self.bothCmdDown)
        #expect(flags(&m, Self.rcmd, Self.lcmdDown) == (false, nil))
        #expect(flags(&m, Self.lcmd, Self.noFlags) == (false, nil))
        #expect(!m.isHUDOpen)
        // Right first, then left pressed while it is held: no fire either.
        _ = flags(&m, Self.rcmd, Self.rcmdDown)
        _ = flags(&m, Self.lcmd, Self.bothCmdDown)
        _ = flags(&m, Self.lcmd, Self.rcmdDown)
        #expect(flags(&m, Self.rcmd, Self.noFlags) == (false, nil))
        #expect(!m.isHUDOpen)
        // Fn held (0x800000): not alone.
        _ = flags(&m, 63, 0x80_0000 | 0x100)
        _ = flags(&m, Self.rcmd, Self.rcmdDown | 0x80_0000)
        #expect(flags(&m, Self.rcmd, 0x80_0000 | 0x100) == (false, nil))
        _ = flags(&m, 63, Self.noFlags)

        // Left command or right option alone are not this trigger.
        #expect(lone(&m, Self.lcmd, Self.lcmdDown) == nil)
        #expect(lone(&m, Self.ropt, Self.roptDown) == nil)
        #expect(!m.isHUDOpen)
        // And it still works after all that.
        #expect(lone(&m, Self.rcmd, Self.rcmdDown) == .showHUD)
    }

    @Test("lone right option trigger; another lone modifier in modal does nothing")
    func loneRightOption() {
        var m = make(triggers: ["ropt"])
        #expect(lone(&m, Self.ropt, Self.roptDown) == .showHUD)
        #expect(lone(&m, Self.rcmd, Self.rcmdDown) == nil)
        #expect(m.isHUDOpen)
        #expect(lone(&m, Self.ropt, Self.roptDown) == .closeHUD)
    }
}
