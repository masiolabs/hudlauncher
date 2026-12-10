import CoreGraphics
import Foundation
import Testing
@testable import HUDLauncherCore

/// Recording a hotkey for Settings through BindingMatcher's recording slot. No event tap, no UI.
@Suite("Hotkey recording (BindingMatcher)")
struct RecordingTests {
    static let s: Int64 = 1, k: Int64 = 40, t: Int64 = 17, esc: Int64 = 53, space: Int64 = 49, f13: Int64 = 105
    static let rcmd: Int64 = 54, lcmd: Int64 = 55, ropt: Int64 = 61, lctrl: Int64 = 59, lopt: Int64 = 58
    static let t0 = Date(timeIntervalSinceReferenceDate: 1_000_000)

    /// The app's bindings: trigger opt+s and btn5, global command btn4, HUD item t.
    func make() -> BindingMatcher {
        var m = BindingMatcher()
        m.triggers = [Hotkey("opt+s")!, Hotkey("btn5")!]
        let back = GlobalKey(trigger: "btn4", label: "Back", type: "keys", value: "cmd+[")
        m.globalCommands = [(Hotkey("btn4")!, back)]
        m.hudItems = [(Hotkey("t")!, HUDCommand(key: "t", label: "T", type: "app", value: "T"))]
        return m
    }

    /// A matcher recording field `id` for a trigger (BindingRules.triggerRefusal), started at t0.
    func recording(id: Int = 7) -> BindingMatcher {
        var m = make()
        #expect(m.startRecording(id: id, at: Self.t0, refusal: BindingRules.triggerRefusal) == nil)
        return m
    }

    func down(
        _ m: inout BindingMatcher, _ code: Int64, _ flags: CGEventFlags = [], repeat r: Bool = false
    ) -> BindingMatcher.Decision {
        m.handle(.keyDown(code: code, isRepeat: r, flags: flags))
    }
    func up(_ m: inout BindingMatcher, _ code: Int64) -> Bool { m.handle(.keyUp(code: code)).swallow }
    func flags(_ m: inout BindingMatcher, _ code: Int64, _ raw: UInt64) -> BindingMatcher.Decision {
        m.handle(.flagsChanged(code: code, flags: raw))
    }
    func event(_ m: BindingMatcher) -> BindingMatcher.RecordEvent? { m.recordEvent?.event }

    // Raw flags: modifier masks plus device side bits (and the non-coalesced 0x100).
    static let ctrl: UInt64 = 0x4_0000, opt: UInt64 = 0x8_0000, cmd: UInt64 = 0x10_0000
    static let none: UInt64 = 0x100

    // MARK: - Recording behaviour

    /// Regression: once recording ends, repeats and the release of the recorded key must stay swallowed, not go
    /// through normal matching.
    @Test("recorded press is swallowed whole: down, repeats and up, even with modifiers released first")
    func recordedPressSwallowedWhole() {
        var m = recording()
        _ = flags(&m, Self.lctrl, Self.ctrl | 0x01 | Self.none)
        _ = flags(&m, Self.lopt, Self.ctrl | Self.opt | 0x21 | Self.none)
        #expect(down(&m, Self.k, [.maskControl, .maskAlternate]) == (true, nil))
        #expect(m.recordEvent?.id == 7)
        #expect(event(m) == .recorded(Hotkey("ctrl+opt+k")!))
        #expect(!m.isRecording)
        // Held: repeats with the modifiers still down.
        for _ in 0..<3 {
            #expect(down(&m, Self.k, [.maskControl, .maskAlternate], repeat: true) == (true, nil))
            #expect(m.recordEvent == nil)  // recorded once
        }
        // Modifiers released first (flagsChanged pass), the key still repeats, then is released.
        #expect(flags(&m, Self.lopt, Self.ctrl | 0x01 | Self.none) == (false, nil))
        #expect(flags(&m, Self.lctrl, Self.none) == (false, nil))
        #expect(down(&m, Self.k, [], repeat: true) == (true, nil))
        #expect(up(&m, Self.k))
        #expect(m.recordEvent == nil)
        // Nothing left over: the next k is an ordinary key again.
        #expect(down(&m, Self.k) == (false, nil))
        #expect(!up(&m, Self.k))
    }

    @Test("recorded press is swallowed whole: down and up, modifiers released first (no repeat)")
    func recordedPressUpAfterModifiers() {
        var m = recording()
        #expect(down(&m, Self.k, [.maskControl, .maskAlternate]) == (true, nil))
        #expect(event(m) == .recorded(Hotkey("ctrl+opt+k")!))
        _ = flags(&m, Self.lctrl, Self.none)
        #expect(up(&m, Self.k))
        #expect(!up(&m, Self.k))
    }

    @Test("a refused press is swallowed, its reason reported, and recording goes on")
    func refusedPressKeepsRecording() {
        var m = recording()
        #expect(down(&m, Self.s) == (true, nil))
        #expect(event(m) == .refused(Hotkey("s")!, BindingRules.reasonPlainKey))
        #expect(m.isRecording)
        #expect(down(&m, Self.s, repeat: true) == (true, nil))  // its repeat: swallowed, nothing reported
        #expect(m.recordEvent == nil)
        #expect(up(&m, Self.s))
        #expect(m.isRecording)
        #expect(down(&m, Self.s, .maskAlternate) == (true, nil))
        #expect(event(m) == .recorded(Hotkey("opt+s")!))
        #expect(!m.isRecording)
        #expect(!m.isHUDOpen)  // opt+s is a trigger, but it was recorded, not acted on
        #expect(up(&m, Self.s))
    }

    @Test("Esc without modifiers cancels; its up is swallowed; with a modifier it is recorded")
    func escCancels() {
        var m = recording()
        #expect(down(&m, Self.esc) == (true, nil))
        #expect(event(m) == .cancelled)
        #expect(!m.isRecording)
        #expect(up(&m, Self.esc))
        #expect(m.cancelRecording(id: 7) == nil)
        #expect(m.expireRecording(at: Self.t0.addingTimeInterval(60)) == nil)

        var w = recording()
        #expect(down(&w, Self.esc, .maskCommand) == (true, nil))
        #expect(event(w) == .recorded(Hotkey("cmd+esc")!))

        var e = recording()
        #expect(down(&e, Self.esc, .maskSecondaryFn) == (true, nil))  // fn alone is not a modifier for Esc
        #expect(event(e) == .cancelled)
    }

    @Test("timeout counts from the start, not from the last key")
    func timeoutFromStart() {
        var m = recording()
        #expect(m.expireRecording(at: Self.t0.addingTimeInterval(5)) == nil)
        _ = down(&m, Self.s)  // refused, keeps recording
        _ = up(&m, Self.s)
        #expect(m.expireRecording(at: Self.t0.addingTimeInterval(10)) == nil)
        _ = flags(&m, Self.lctrl, Self.ctrl | 0x01 | Self.none)
        _ = flags(&m, Self.lctrl, Self.none)
        #expect(m.expireRecording(at: Self.t0.addingTimeInterval(14.9)) == nil)
        let end = m.expireRecording(at: Self.t0.addingTimeInterval(15))
        #expect(end?.id == 7 && end?.event == .timedOut)
        #expect(!m.isRecording)
        #expect(m.expireRecording(at: Self.t0.addingTimeInterval(30)) == nil)  // reported once
        #expect(m.cancelRecording(id: 7) == nil)
        // After the end keys are ordinary again.
        #expect(down(&m, Self.s, .maskAlternate) == (true, .showHUD))
    }

    @Test("held modifiers are previewed; flagsChanged passes")
    func modifiersPreview() {
        var m = recording()
        #expect(flags(&m, Self.lctrl, Self.ctrl | 0x01 | Self.none) == (false, nil))
        #expect(event(m) == .preview("⌃ …"))
        #expect(flags(&m, Self.lopt, Self.ctrl | Self.opt | 0x21 | Self.none) == (false, nil))
        #expect(event(m) == .preview("⌃ ⌥ …"))
        #expect(m.recordEvent?.id == 7)
        _ = flags(&m, Self.lopt, Self.ctrl | 0x01 | Self.none)
        #expect(event(m) == .preview("⌃ …"))
        _ = flags(&m, Self.lctrl, Self.none)
        #expect(event(m) == .preview(""))
        #expect(m.isRecording)
        #expect(BindingMatcher.modifierPreview(flags: Self.ctrl | Self.opt | 0x2_0000 | Self.cmd) == "⌃ ⌥ ⇧ ⌘ …")
        #expect(BindingMatcher.modifierPreview(flags: 0x80_0000) == "")  // fn alone is not shown
    }

    // MARK: - Single end, replacement, stale id

    @Test("exactly one end: cancel after a recorded end returns nil")
    func singleEnd() {
        var m = recording()
        _ = down(&m, Self.f13)
        #expect(event(m) == .recorded(Hotkey("f13")!))
        #expect(m.cancelRecording(id: 7) == nil)
        #expect(m.expireRecording(at: Self.t0.addingTimeInterval(100)) == nil)

        var c = recording()
        #expect(c.cancelRecording(id: 7)?.event == .cancelled)
        #expect(c.cancelRecording(id: 7) == nil)
        #expect(c.expireRecording(at: Self.t0.addingTimeInterval(100)) == nil)
        #expect(down(&c, Self.k, .maskCommand) == (false, nil))  // no longer recording
        #expect(c.recordEvent == nil)
    }

    @Test("starting a recording while one runs ends the old one as cancelled")
    func startReplaces() {
        var m = recording(id: 1)
        let old = m.startRecording(id: 2, at: Self.t0.addingTimeInterval(10), refusal: BindingRules.triggerRefusal)
        #expect(old?.id == 1 && old?.event == .cancelled)
        #expect(m.cancelRecording(id: 1) == nil)  // stale id
        #expect(m.isRecording)
        // The new one times out 15 s after ITS start.
        #expect(m.expireRecording(at: Self.t0.addingTimeInterval(20)) == nil)
        #expect(m.expireRecording(at: Self.t0.addingTimeInterval(25))?.id == 2)
    }

    @Test("cancel with a stale id returns nil and keeps the running recording")
    func staleCancel() {
        var m = recording(id: 3)
        #expect(m.cancelRecording(id: 4) == nil)
        #expect(m.isRecording)
        _ = down(&m, Self.k, .maskCommand)
        #expect(m.recordEvent?.id == 3)
        #expect(event(m) == .recorded(Hotkey("cmd+k")!))
    }

    // MARK: - Mouse, clicks

    @Test("mouse button 3+ is recorded on press and its up swallowed; clicks and scrolls pass")
    func mouseRecorded() {
        var m = recording()
        #expect(m.handle(.click) == (false, nil))
        #expect(m.handle(.scroll) == (false, nil))
        #expect(m.recordEvent == nil)
        #expect(m.isRecording)  // the click on Record or Cancel must reach Settings
        #expect(m.handle(.mouseDown(button: 4, flags: .maskCommand)) == (true, nil))
        #expect(event(m) == .recorded(Hotkey("cmd+btn5")!))
        #expect(m.handle(.mouseUp(button: 4)).swallow)
        #expect(!m.handle(.mouseUp(button: 4)).swallow)
        #expect(!m.isHUDOpen)
    }

    // MARK: - Lone modifiers

    @Test("lone right command is recorded on release; on press only a preview")
    func loneRightRecorded() {
        var m = recording()
        #expect(flags(&m, Self.rcmd, Self.cmd | 0x10 | Self.none) == (false, nil))
        #expect(event(m) == .preview("⌘ …"))
        #expect(m.isRecording)
        #expect(flags(&m, Self.rcmd, Self.none) == (false, nil))
        #expect(event(m) == .recorded(Hotkey("rcmd")!))
        #expect(!m.isRecording)
    }

    @Test("lone left command is refused on release and recording goes on")
    func loneLeftRefused() {
        var m = recording()
        _ = flags(&m, Self.lcmd, Self.cmd | 0x08 | Self.none)
        _ = flags(&m, Self.lcmd, Self.none)
        #expect(event(m) == .refused(Hotkey("lcmd")!, BindingRules.reasonLeftModifier))
        #expect(m.isRecording)
        _ = flags(&m, Self.ropt, Self.opt | 0x40 | Self.none)
        _ = flags(&m, Self.ropt, Self.none)
        #expect(event(m) == .recorded(Hotkey("ropt")!))
    }

    @Test("right command used with a key is not recorded as lone")
    func rightCommandWithKey() {
        var m = recording()
        _ = flags(&m, Self.rcmd, Self.cmd | 0x10 | Self.none)
        #expect(down(&m, Self.space, .maskCommand) == (true, nil))
        #expect(event(m) == .recorded(Hotkey("cmd+space")!))
        _ = flags(&m, Self.rcmd, Self.none)
        #expect(m.recordEvent == nil)  // already ended; the release reports nothing
        #expect(up(&m, Self.space))
    }

    @Test("a HUD item field refuses lone modifiers and the triggers")
    func itemFieldRefusals() {
        var m = make()
        let triggers = m.triggers
        _ = m.startRecording(id: 9, at: Self.t0) { BindingRules.itemKeyRefusal($0, triggers: triggers) }
        _ = flags(&m, Self.rcmd, Self.cmd | 0x10 | Self.none)
        _ = flags(&m, Self.rcmd, Self.none)
        #expect(event(m) == .refused(Hotkey("rcmd")!, BindingRules.reasonItemLone))
        _ = down(&m, Self.s, .maskAlternate)
        #expect(event(m) == .refused(Hotkey("opt+s")!, BindingRules.reasonItemTrigger))
        _ = down(&m, Self.t)
        #expect(event(m) == .recorded(Hotkey("t")!))
    }

    // MARK: - Why a recording cannot see keys

    @Test("recording explains a stopped, paused or unpermitted service, and Secure Input with its holder")
    func recordingUnavailableReasons() {
        let none: () -> String? = { nil }
        #expect(KeyInterceptor.recordingUnavailable(service: .running, secureInput: false, suspect: none) == nil)
        for state in [ServicePolicy.State.stoppedByUser, .noPermission, .paused(until: Date())] {
            #expect(KeyInterceptor.recordingUnavailable(service: state, secureInput: true, suspect: none) != nil)
        }
        let secure = KeyInterceptor.recordingUnavailable(service: .running, secureInput: true, suspect: { "Terminal" })
        #expect(secure?.contains("Terminal") == true)
        #expect(
            KeyInterceptor.recordingUnavailable(service: .running, secureInput: true, suspect: none)?
                .contains("another app") == true)
    }
}
