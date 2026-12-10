import CoreGraphics
import Testing
@testable import HUDLauncherCore

/// What a Press keys action posts for its sequence (ActionRunner.keystroke): the parse only, nothing is posted.
@Suite("Press keys parsing (ActionRunner.keystroke)")
struct KeystrokeTests {
    typealias K = ActionRunner.Keystroke

    @Test(
        "combos give the ANSI key code and the modifier flags",
        arguments: [
            ("cmd+shift+4", K.key(code: 21, flags: [.maskCommand, .maskShift])),
            ("shift+cmd+4", K.key(code: 21, flags: [.maskCommand, .maskShift])),
            ("a", K.key(code: 0, flags: [])),
            ("ctrl+opt+shift+cmd+a", K.key(code: 0, flags: [.maskControl, .maskAlternate, .maskShift, .maskCommand])),
            ("cmd+[", K.key(code: 33, flags: [.maskCommand])),
            ("cmd+space", K.key(code: 49, flags: [.maskCommand])),
            ("return", K.key(code: 36, flags: [])),
            ("enter", K.key(code: 36, flags: [])),
            ("esc", K.key(code: 53, flags: [])),
            ("escape", K.key(code: 53, flags: [])),
            ("f5", K.key(code: 96, flags: [.maskSecondaryFn])),
            ("kp5", K.key(code: 87, flags: [])),
            ("Command+Option+K", K.key(code: 40, flags: [.maskCommand, .maskAlternate])),
            (" cmd + v ", K.key(code: 9, flags: [.maskCommand])),
        ])
    func combos(sequence: String, expected: K) {
        #expect(ActionRunner.keystroke(for: sequence) == expected)
    }

    @Test("fn is posted for ordinary keys when asked, and always on the keys a real keyboard marks with it")
    func fnFlag() {
        #expect(ActionRunner.keystroke(for: "fn+a") == .key(code: 0, flags: [.maskSecondaryFn]))
        #expect(ActionRunner.keystroke(for: "fn+left") == .key(code: 123, flags: [.maskSecondaryFn, .maskNumericPad]))
        #expect(ActionRunner.keystroke(for: "fn+f1") == .key(code: 122, flags: [.maskSecondaryFn]))
    }

    @Test("arrows and F-keys carry the flags a real keyboard gives them (App Exposé's ctrl+Down needs fn)")
    func hardwareFlags() {
        #expect(
            ActionRunner.keystroke(for: "ctrl+down")
                == .key(code: 125, flags: [.maskControl, .maskSecondaryFn, .maskNumericPad]))
        #expect(ActionRunner.keystroke(for: "home") == .key(code: 115, flags: [.maskSecondaryFn]))
        #expect(ActionRunner.keystroke(for: "cmd+a") == .key(code: 0, flags: [.maskCommand]))
    }

    @Test("key<N> posts that code only when the table has no name for it")
    func unnamedCodes() {
        #expect(ActionRunner.keystroke(for: "key52") == .key(code: 52, flags: []))
        #expect(ActionRunner.keystroke(for: "cmd+key52") == .key(code: 52, flags: [.maskCommand]))
        #expect(ActionRunner.keystroke(for: "key114") == nil)  // 114 is named "help"
        #expect(ActionRunner.keystroke(for: "key57") == nil)  // Caps Lock
    }

    @Test(
        "media keys are posted as media keys, and their modifiers are ignored",
        arguments: [
            ("volumeup", Int32(0)), ("volumedown", 1), ("brightnessup", 2), ("brightnessdown", 3), ("mute", 7),
            ("playpause", 16), ("nexttrack", 17), ("prevtrack", 18),
        ])
    func mediaKeys(name: String, nxType: Int32) {
        #expect(ActionRunner.keystroke(for: name) == .media(nxType))
        #expect(ActionRunner.keystroke(for: "cmd+shift+\(name)") == .media(nxType))
    }

    @Test(
        "nothing to post: unreadable sequences, mouse buttons, lone modifiers, unknown names",
        arguments: [
            "", "+", "cmd", "cmd+shift", "a+b", "btn4", "cmd+btn5", "rcmd", "lshift", "hello", "f21", "key200",
        ])
    func nothingToPost(sequence: String) {
        #expect(ActionRunner.keystroke(for: sequence) == nil)
    }
}
