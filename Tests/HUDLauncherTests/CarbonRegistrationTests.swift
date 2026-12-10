import Carbon.HIToolbox
import Testing
@testable import HUDLauncherCore

/// Which hotkeys the Carbon fallback would register, and with what (CarbonHotkeys.carbonKey). Nothing is
/// registered here.
@Suite("Carbon fallback registration choice")
struct CarbonRegistrationTests {
    func key(_ text: String) -> (code: UInt32, mods: UInt32)? {
        guard let hotkey = Hotkey(text) else { Issue.record("cannot parse \(text)"); return nil }
        return CarbonHotkeys.carbonKey(for: hotkey)
    }

    @Test(
        "keyboard hotkeys register with their key code and the Carbon modifier mask",
        arguments: [
            ("opt+s", UInt32(1), UInt32(optionKey)),
            ("cmd+shift+k", 40, UInt32(cmdKey | shiftKey)),
            ("ctrl+opt+shift+cmd+a", 0, UInt32(controlKey | optionKey | shiftKey | cmdKey)),
            ("ctrl+opt+f19", 80, UInt32(controlKey | optionKey)),
            ("f13", 105, 0),
            ("key52", 52, 0),
            ("cmd+kp5", 87, UInt32(cmdKey)),
        ])
    func registered(text: String, code: UInt32, mods: UInt32) throws {
        let result = try #require(key(text))
        #expect(result.code == code)
        #expect(result.mods == mods)
    }

    @Test("an arrow or F-key with fn written registers, since fn is dropped for them when parsed")
    func implicitFn() throws {
        let result = try #require(key("fn+ctrl+left"))
        #expect(result.code == 123 && result.mods == UInt32(controlKey))
    }

    @Test(
        "skipped: mouse buttons, fn with an ordinary key, lone modifiers, media-only keys",
        arguments: [
            "btn3", "btn5", "cmd+btn4", "fn+a", "fn+ctrl+k", "rcmd", "ropt", "lcmd", "playpause", "nexttrack",
            "unknownname",
        ])
    func skipped(text: String) {
        #expect(key(text) == nil)
    }

    @Test("CURRENT BEHAVIOUR: media keys with a keyboard key code (volume, mute) would register")
    func mediaKeysWithCodes() {
        // BindingRules refuses media keys as triggers and global keys, so they never reach register(); this only
        // pins that carbonKey itself does not filter them.
        #expect(key("volumeup")?.code == 72)
        #expect(key("mute")?.code == 74)
    }

    @Test("what an armed config hands to Carbon: triggers and global keys, minus mouse and lone ones")
    func armedConfig() {
        let commands = [
            GlobalKey(trigger: "btn4", label: "Back", type: "keys", value: "cmd+["),
            GlobalKey(trigger: "cmd+shift+k", label: "Note", type: "shell", value: "echo"),
            GlobalKey(trigger: "f13", label: "F13", type: "shell", value: "date"),
        ]
        let armed = BindingRules.arm(triggers: ["opt+s", "btn5", "rcmd"], globalCommands: commands, items: [])
        let handed = armed.triggers + armed.globalCommands.map { $0.0 }
        let registered = handed.filter { CarbonHotkeys.carbonKey(for: $0) != nil }.map(\.string)
        #expect(registered == ["opt+s", "shift+cmd+k", "f13"])
    }
}
