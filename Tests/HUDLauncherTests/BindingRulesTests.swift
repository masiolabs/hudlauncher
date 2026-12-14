import Testing
@testable import HUDLauncherCore

/// What may be bound as a HUD trigger, a global command or a HUD item key, and what a config arms.
@Suite("Binding rules")
struct BindingRulesTests {
    func trigger(_ s: String) -> String? { BindingRules.triggerRefusal(Hotkey(s)!) }
    func item(_ s: String, triggers: [String] = ["opt+s"]) -> String? {
        BindingRules.itemKeyRefusal(Hotkey(s)!, triggers: triggers.map { Hotkey($0)! })
    }

    @Test(
        "triggers: plain typing keys refused; F-keys, lone right modifiers, unnamed codes, btn3+ and modified keys accepted"
    )
    func triggerRules() {
        // Accepted without a modifier. (110 is a key code with no name; 114 is "help".)
        for s in ["f1", "f13", "f20", "rcmd", "ropt", "key110", "key52", "btn3", "btn4", "btn12"] {
            #expect(trigger(s) == nil, "\(s)")
        }
        // Accepted with a modifier: anything known.
        for s in [
            "opt+s", "cmd+space", "ctrl+return", "cmd+tab", "shift+left", "opt+pagedown", "cmd+esc",
            "opt+kp1", "cmd+help", "ctrl+f5", "cmd+btn4", "opt+key110", "fn+a", "opt+1",
        ] {
            #expect(trigger(s) == nil, "\(s)")
        }
        // Refused alone: typing and navigation keys, keypad.
        for s in [
            "s", "a", "1", "space", "return", "tab", "left", "up", "home", "end", "pageup", "pagedown",
            "backspace", "delete", "kp1", "kpenter", "help", "section", "`",
        ] {
            #expect(trigger(s) == BindingRules.reasonPlainKey, "\(s)")
        }
        // fn does not count as a modifier for keys where macOS sets it implicitly.
        #expect(trigger("fn+left") == BindingRules.reasonPlainKey)
        #expect(trigger("esc") == BindingRules.reasonEsc)
        // Left modifiers and right ctrl / shift alone.
        for s in ["lcmd", "lopt", "lctrl", "lshift", "rshift", "rctrl"] {
            #expect(trigger(s) == BindingRules.reasonLeftModifier, "\(s)")
        }
        // Right command or option with modifiers.
        #expect(trigger("shift+rcmd") == BindingRules.reasonLoneWithModifiers)
        #expect(trigger("cmd+ropt") == BindingRules.reasonLoneWithModifiers)
        // Left and right mouse buttons never, with or without modifiers.
        for s in ["btn1", "btn2", "cmd+btn1", "ctrl+btn2"] {
            #expect(trigger(s) == BindingRules.reasonClick, "\(s)")
        }
        // Unknown names.
        for s in ["foo", "btnx", "f21", "btn0", "opt+foo", "cmd+f21", "key114", "key128", "opt+numpad1"] {
            #expect(trigger(s)?.hasPrefix("Unknown key") == true, "\(s)")
        }
    }

    @Test("HUD item keys: any known key or btn3+; not esc alone, a trigger, a lone modifier, btn1/2 or unknown")
    func itemKeyRules() {
        for s in [
            "t", "1", "space", "return", "left", "opt+k", "cmd+esc", "f5", "kp1", "key110", "btn3", "btn4",
            "cmd+btn5", "s", "cmd+s",
        ] {
            #expect(item(s) == nil, "\(s)")
        }
        #expect(item("esc") == BindingRules.reasonItemEsc)
        #expect(item("opt+s") == BindingRules.reasonItemTrigger)
        #expect(item("btn5", triggers: ["opt+s", "btn5"]) == BindingRules.reasonItemTrigger)
        #expect(item("f13", triggers: ["f13"]) == BindingRules.reasonItemTrigger)
        for s in ["rcmd", "ropt", "lcmd", "lshift", "rctrl"] {
            #expect(item(s) == BindingRules.reasonItemLone, "\(s)")
        }
        #expect(item("rcmd", triggers: ["rcmd"]) == BindingRules.reasonItemLone)
        for s in ["btn1", "btn2", "opt+btn1"] {
            #expect(item(s) == BindingRules.reasonClick, "\(s)")
        }
        for s in ["foo", "btnx", "f21", "opt+foo"] {
            #expect(item(s)?.hasPrefix("Unknown key") == true, "\(s)")
        }
    }

    static func cmd(_ trigger: String, _ label: String) -> GlobalKey {
        GlobalKey(trigger: trigger, label: label, type: "shell", value: "echo \(label)")
    }
    static func it(_ key: String, _ label: String) -> HUDCommand {
        HUDCommand(key: key, label: label, type: "app", value: label)
    }

    @Test("config: an empty key is an entry with nothing bound: not armed and not a problem")
    func emptyKeysAreUnbound() {
        let a = BindingRules.arm(
            triggers: ["", "opt+s"], globalCommands: [Self.cmd("", "New"), Self.cmd(" ", "Blank")],
            items: [Self.it("", "New item")])
        #expect(a.triggers == [Hotkey("opt+s")!])
        #expect(a.globalCommands.isEmpty && a.hudItems.isEmpty)
        #expect(a.problems.isEmpty)
    }

    @Test("config: refused, duplicate, sixth-and-later and unreadable bindings are not armed, with a problem each")
    func configProblemsNotArmed() {
        let triggers = ["opt+s", "s", "alt+s", "btn5", "opt+s+k", "f13", "rcmd", "f14", "f15"]
        let commands = [
            Self.cmd("btn5", "Dup trigger"), Self.cmd("cmd+shift+k", "Note"),
            Self.cmd("shift+cmd+k", "Dup note"), Self.cmd("k", "Plain"), Self.cmd("btn4", "Back"),
            Self.cmd("", "Empty"),
        ]
        let items = [
            Self.it("t", "Terminal"), Self.it("T", "Dup t"), Self.it("esc", "Esc"),
            Self.it("opt+s", "On trigger"), Self.it("f13", "On f13"), Self.it("btn4", "Fwd"),
            Self.it("s+k", "Bad"),
        ]
        let a = BindingRules.arm(triggers: triggers, globalCommands: commands, items: items)

        // The first of equal ones is armed; at most 5 triggers counted by position in the list.
        #expect(a.triggers == [Hotkey("opt+s")!, Hotkey("btn5")!])
        #expect(a.globalCommands.map { $0.1.label } == ["Note", "Back"])
        #expect(a.globalCommands.map { $0.0 } == [Hotkey("cmd+shift+k")!, Hotkey("btn4")!])
        // Item btn4 may share a global command's button (it only acts inside the HUD); f13 is not an armed trigger.
        #expect(a.hudItems.map { $0.1.label } == ["Terminal", "On f13", "Fwd"])

        typealias P = BindingRules.Problem
        #expect(
            a.problems.map(\.owner) == [
                .trigger(1), .trigger(2), .trigger(4), .trigger(5), .trigger(6), .trigger(7), .trigger(8),
                .globalCommand(0), .globalCommand(2), .globalCommand(3),
                .hudItem(1), .hudItem(2), .hudItem(3), .hudItem(6),
            ])
        let reason = { (o: P.Owner) in a.problems.first { $0.owner == o }?.reason }
        #expect(reason(.trigger(1)) == BindingRules.reasonPlainKey)
        #expect(reason(.trigger(2)) == "Already used by HUD trigger 1.")
        #expect(reason(.trigger(4)) == "Cannot read «opt+s+k».")
        for i in 5...8 { #expect(reason(.trigger(i)) == "At most 5 triggers.") }
        #expect(reason(.globalCommand(0)) == "Already used by HUD trigger 4.")
        #expect(reason(.globalCommand(2)) == "Already used by global key «Note».")
        #expect(reason(.globalCommand(3)) == BindingRules.reasonPlainKey)
        #expect(reason(.globalCommand(5)) == nil)  // empty: nothing bound yet, not a problem
        #expect(reason(.hudItem(1)) == "Already used by HUD command «Terminal».")
        #expect(reason(.hudItem(2)) == BindingRules.reasonItemEsc)
        #expect(reason(.hudItem(3)) == BindingRules.reasonItemTrigger)
        #expect(reason(.hudItem(6)) == "Cannot read «s+k».")
        // The problem keeps the text as written in the config.
        #expect(a.problems.first { $0.owner == .globalCommand(2) }?.text == "shift+cmd+k")
    }

    @Test("config: exactly 5 valid triggers are all armed")
    func fiveTriggersArmed() {
        let five = ["opt+s", "btn5", "f13", "rcmd", "ropt"]
        let a = BindingRules.arm(triggers: five, globalCommands: [], items: [])
        #expect(a.triggers == five.map { Hotkey($0)! })
        #expect(a.problems.isEmpty)
    }

    @Test("config: a global command equal to a trigger is dropped, whatever the spelling")
    func commandClashesWithTrigger() {
        let a = BindingRules.arm(triggers: ["opt+s"], globalCommands: [Self.cmd("alt+S", "Clash")], items: [])
        #expect(a.globalCommands.isEmpty)
        #expect(
            a.problems == [
                BindingRules.Problem(
                    owner: .globalCommand(0), text: "alt+S",
                    reason: "Already used by HUD trigger 1.")
            ])
    }

    @Test("config: the default config arms cleanly")
    func defaultConfigArms() {
        let a = BindingRules.arm(triggers: GlobalConfig().triggers, globalCommands: [], items: [Self.it("t", "T")])
        #expect(a.triggers == [Hotkey("opt+s")!])
        #expect(a.hudItems.count == 1)
        #expect(a.problems.isEmpty)
    }

    // MARK: - Media keys and Press keys

    @Test("media keys are refused as triggers, global keys and HUD item keys, with or without modifiers")
    func mediaKeysRefused() {
        for name in KeyCodes.mediaKeys.keys {
            #expect(trigger(name) == BindingRules.reasonMediaKey, "\(name)")
            #expect(trigger("cmd+\(name)") == BindingRules.reasonMediaKey, "\(name)")
            #expect(item(name) == BindingRules.reasonMediaKey, "\(name)")
        }
        let a = BindingRules.arm(
            triggers: ["volumeup"], globalCommands: [Self.cmd("mute", "M")],
            items: [Self.it("playpause", "P")])
        #expect(a.triggers.isEmpty && a.globalCommands.isEmpty && a.hudItems.isEmpty)
        #expect(a.problems.map(\.reason) == Array(repeating: BindingRules.reasonMediaKey, count: 3))
    }

    @Test("Press keys: mouse buttons and lone modifiers refused, everything else allowed")
    func pressKeysRules() {
        func press(_ s: String) -> String? { BindingRules.pressKeysRefusal(Hotkey(s)!) }
        for s in [
            "a", "esc", "cmd+tab", "cmd+space", "return", "f5", "opt+s", "volumeup", "mute", "brightnessdown",
            "kp1", "key110", "shift+left",
        ] {
            #expect(press(s) == nil, "\(s)")
        }
        for s in ["btn1", "btn4", "cmd+btn5"] { #expect(press(s) == BindingRules.reasonPressMouse, "\(s)") }
        for s in ["rcmd", "ropt", "lshift", "lctrl", "cmd+rcmd"] {
            #expect(press(s) == BindingRules.reasonPressLone, "\(s)")
        }
        #expect(press("nosuchkey") != nil)
    }

    @Test("config: an entry of an unknown type is not armed, and its key stays free for a later known entry")
    func unknownTypeNotArmed() {
        let items = [
            HUDCommand(key: "x", label: "Future", type: "plugin", value: "v"), Self.it("x", "Known"),
        ]
        let commands = [
            GlobalKey(trigger: "f13", label: "Future", type: "plugin", value: "v"), Self.cmd("f13", "Known"),
        ]
        let a = BindingRules.arm(triggers: ["opt+s"], globalCommands: commands, items: items)
        #expect(a.hudItems.map { $0.1.label } == ["Known"])
        #expect(a.globalCommands.map { $0.1.label } == ["Known"])
        #expect(a.problems.count == 2)
        #expect(
            a.problems.contains { $0.owner == .hudItem(0) && $0.reason == BindingRules.reasonUnknownType("plugin") })
        #expect(a.problems.contains { $0.owner == .globalCommand(0) && $0.reason.contains("«plugin»") })
    }
}
