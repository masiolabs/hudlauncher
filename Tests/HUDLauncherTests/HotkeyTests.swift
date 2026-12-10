import CoreGraphics
import Testing
@testable import HUDLauncherCore

@Suite("Hotkey parsing and normalisation")
struct HotkeyTests {
    @Test(
        "modifiers are emitted in canonical order whatever the input order",
        arguments: [
            ("opt+s", "opt+s"),
            ("cmd+shift+k", "shift+cmd+k"),
            ("shift+cmd+ctrl+4", "ctrl+shift+cmd+4"),
            ("cmd+opt+ctrl+shift+a", "ctrl+opt+shift+cmd+a"),
            ("s+opt", "opt+s"),  // key may come before modifiers
            ("fn+a", "fn+a"),
            ("cmd+fn+ctrl+a", "ctrl+cmd+fn+a"),
        ])
    func canonicalOrder(input: String, expected: String) {
        #expect(Hotkey(input)?.string == expected)
    }

    @Test(
        "modifier aliases",
        arguments: [
            ("control+a", "ctrl+a"), ("ctl+a", "ctrl+a"),
            ("option+a", "opt+a"), ("alt+a", "opt+a"),
            ("command+a", "cmd+a"),
            ("function+a", "fn+a"), ("globe+a", "fn+a"),
        ])
    func modifierAliases(input: String, expected: String) {
        #expect(Hotkey(input)?.string == expected)
    }

    @Test(
        "key aliases",
        arguments: [
            ("enter", "return"), ("escape", "esc"), ("forwarddelete", "delete"),
            ("pgup", "pageup"), ("pgdn", "pagedown"), ("pgdown", "pagedown"),
        ])
    func keyAliases(alias: String, key: String) {
        #expect(Hotkey("cmd+\(alias)")?.key == key)
        #expect(KeyCodes.code(for: alias) == KeyCodes.code(for: key))
    }

    @Test("case, whitespace and repeated or empty tokens are tolerated")
    func lenientTokens() {
        #expect(Hotkey("OPT+S")?.string == "opt+s")
        #expect(Hotkey(" cmd + shift + k ")?.string == "shift+cmd+k")
        #expect(Hotkey("opt++s")?.string == "opt+s")
        #expect(Hotkey("opt+opt+s")?.string == "opt+s")
        #expect(Hotkey("opt+alt+s")?.string == "opt+s")
    }

    @Test(
        "fn is dropped for keys where macOS sets it implicitly",
        arguments: [
            "left", "right", "up", "down", "home", "end", "pageup", "pagedown", "delete", "f1", "f12", "f20",
        ])
    func fnDroppedForImplicitKeys(key: String) {
        let hk = Hotkey("fn+cmd+\(key)")
        #expect(hk?.modifiers == ["cmd"])
        #expect(hk?.string == "cmd+\(key)")
        #expect(Hotkey("fn+\(key)") == Hotkey(key))
    }

    @Test("fn is kept for ordinary keys, including backspace and return")
    func fnKeptForOrdinaryKeys() {
        #expect(Hotkey("fn+a")?.modifiers == ["fn"])
        #expect(Hotkey("fn+backspace")?.modifiers == ["fn"])
        #expect(Hotkey("fn+return")?.modifiers == ["fn"])
    }

    @Test("memberwise init also drops implicit fn")
    func memberwiseInitDropsFn() {
        #expect(Hotkey(modifiers: ["fn", "opt"], key: "f5").modifiers == ["opt"])
        #expect(Hotkey(modifiers: ["fn", "opt"], key: "s").modifiers == ["fn", "opt"])
    }

    @Test("mouse buttons")
    func mouseButtons() {
        let hk = Hotkey("btn5")
        #expect(hk?.key == "btn5")
        #expect(hk?.modifiers == [])
        #expect(hk?.isMouse == true)
        #expect(Hotkey("cmd+btn4")?.string == "cmd+btn4")
        #expect(Hotkey("cmd+btn4")?.isMouse == true)
        #expect(Hotkey("opt+s")?.isMouse == false)
    }

    @Test(
        "invalid strings give nil",
        arguments: [
            "", "+", " + ", "opt", "opt+cmd", "fn", "s+k", "opt+s+k", "btn4+btn5",
        ])
    func invalid(input: String) {
        #expect(Hotkey(input) == nil)
    }

    /// CURRENT BEHAVIOUR (suspected weakness): the parser does not check that the key exists.
    /// Unknown key names and malformed "btn" names parse fine and simply never match an event.
    /// Settings / config therefore accept e.g. "opt+foo" silently.
    @Test(
        "CURRENT BEHAVIOUR: unknown key names are accepted, not rejected",
        arguments: [
            "opt+foo", "btn0", "btnx", "cmd+f21", "ctrl+numpad1",
        ])
    func unknownKeyNamesAccepted(input: String) {
        #expect(Hotkey(input) != nil)
        // ...but BindingRules refuses them, so they are never armed or recorded.
        let hk = Hotkey(input)!
        #expect(!KeyCodes.isKnownKey(hk.key))
        #expect(BindingRules.triggerRefusal(hk) != nil)
        #expect(BindingRules.itemKeyRefusal(hk, triggers: []) != nil)
    }

    /// CURRENT BEHAVIOUR: key aliases are applied only by the string parser; the memberwise
    /// init keeps the raw name, so it is not equal to the parsed form.
    @Test("CURRENT BEHAVIOUR: memberwise init does not resolve key aliases")
    func memberwiseInitKeepsAlias() {
        #expect(Hotkey(modifiers: [], key: "enter").key == "enter")
        #expect(Hotkey(modifiers: [], key: "enter") != Hotkey("enter"))
        // The rules see an alias as a known key (KeyCodes.code resolves it); bindings reach them through
        // the string parser or the recorder, which always give the resolved name.
        #expect(KeyCodes.isKnownKey("enter"))
        #expect(BindingRules.triggerRefusal(Hotkey("cmd+enter")!) == nil)
        #expect(Hotkey("cmd+enter")!.key == "return")
    }

    @Test("cgFlags")
    func cgFlags() {
        #expect(Hotkey("a")!.cgFlags == [])
        #expect(Hotkey("ctrl+a")!.cgFlags == .maskControl)
        #expect(Hotkey("opt+a")!.cgFlags == .maskAlternate)
        #expect(Hotkey("shift+a")!.cgFlags == .maskShift)
        #expect(Hotkey("cmd+a")!.cgFlags == .maskCommand)
        #expect(Hotkey("fn+a")!.cgFlags == .maskSecondaryFn)
        #expect(
            Hotkey("ctrl+opt+shift+cmd+fn+a")!.cgFlags
                == [.maskControl, .maskAlternate, .maskShift, .maskCommand, .maskSecondaryFn])
        #expect(Hotkey("fn+left")!.cgFlags == [])  // fn dropped for implicit-fn keys
    }

    @Test("init from CGEventFlags")
    func initFromCGEventFlags() {
        #expect(Hotkey(key: "s", flags: CGEventFlags()).string == "s")
        #expect(Hotkey(key: "s", flags: .maskAlternate) == Hotkey("opt+s"))
        #expect(Hotkey(key: "k", flags: [.maskCommand, .maskShift]) == Hotkey("cmd+shift+k"))
        #expect(
            Hotkey(key: "a", flags: [.maskControl, .maskAlternate, .maskShift, .maskCommand, .maskSecondaryFn]).string
                == "ctrl+opt+shift+cmd+fn+a")
        // Non-modifier bits (caps lock, numeric pad, non-coalesced) are ignored.
        #expect(
            Hotkey(key: "s", flags: [.maskAlternate, .maskAlphaShift, .maskNumericPad, .maskNonCoalesced])
                == Hotkey("opt+s"))
        // Arrow keys arrive with fn (and numeric pad) set by macOS: fn is dropped.
        #expect(Hotkey(key: "left", flags: [.maskSecondaryFn, .maskNumericPad, .maskCommand]) == Hotkey("cmd+left"))
    }

    @Test("cgFlags round-trips through init(key:flags:)")
    func cgFlagsRoundTrip() {
        for s in ["a", "ctrl+a", "opt+shift+s", "ctrl+opt+shift+cmd+fn+a", "cmd+f5", "btn5", "cmd+btn4"] {
            let hk = Hotkey(s)!
            #expect(Hotkey(key: hk.key, flags: hk.cgFlags) == hk)
        }
    }

    @Test("KeyCodes: name and code tables are a bijection")
    func keyCodesBijection() {
        #expect(KeyCodes.codeByName.count == KeyCodes.nameByCode.count)
        for (code, name) in KeyCodes.nameByCode {
            #expect(KeyCodes.code(for: name) == code)
            #expect(KeyCodes.name(for: code) == name)
        }
        #expect(KeyCodes.name(for: 52) == nil)
        #expect(KeyCodes.code(for: "nope") == nil)
        #expect(KeyCodes.code(for: "esc") == 53)
        #expect(KeyCodes.code(for: "s") == 1)
    }

    // MARK: - Key codes the app has no name for, lone modifiers, display

    /// 110 is in neither nameByCode nor loneByCode.
    static let unnamed: Int64 = 110

    @Test("nameOrCode: the name, or key<N> for a code without one")
    func nameOrCode() {
        #expect(KeyCodes.nameOrCode(for: 1) == "s")
        #expect(KeyCodes.nameOrCode(for: 114) == "help")
        #expect(KeyCodes.nameOrCode(for: 83) == "kp1")
        #expect(KeyCodes.nameOrCode(for: Self.unnamed) == "key110")
        #expect(KeyCodes.nameOrCode(for: 52) == "key52")
        #expect(KeyCodes.code(for: "key110") == Self.unnamed)
        #expect(Hotkey(key: KeyCodes.nameOrCode(for: Self.unnamed), flags: CGEventFlags()) == Hotkey("key110"))
    }

    @Test("unnamedCode: only for codes with no name and no lone modifier")
    func unnamedCode() {
        #expect(KeyCodes.nameByCode[Self.unnamed] == nil && KeyCodes.loneByCode[Self.unnamed] == nil)
        #expect(KeyCodes.unnamedCode("key110") == 110)
        #expect(KeyCodes.unnamedCode("key0") == nil)  // a
        #expect(KeyCodes.unnamedCode("key114") == nil)  // help
        #expect(KeyCodes.unnamedCode("key57") == nil)  // Caps Lock: a modifier, never a trigger key
        #expect(KeyCodes.unnamedCode("key63") == nil)  // Fn
        #expect(KeyCodes.unnamedCode("key83") == nil)  // kp1: keypad keys have names
        #expect(KeyCodes.unnamedCode("key54") == nil)  // rcmd
        #expect(KeyCodes.unnamedCode("key55") == nil)  // lcmd
        #expect(KeyCodes.unnamedCode("key128") == nil)  // out of range
        #expect(KeyCodes.unnamedCode("key-1") == nil)
        #expect(KeyCodes.unnamedCode("keyx") == nil)
        #expect(KeyCodes.unnamedCode("110") == nil)
        for code in KeyCodes.nameByCode.keys { #expect(KeyCodes.unnamedCode("key\(code)") == nil) }
        for code in KeyCodes.loneByCode.keys { #expect(KeyCodes.unnamedCode("key\(code)") == nil) }
        for code: Int64 in [65, 67, 69, 71, 75, 76, 78, 81, 82, 83, 84, 85, 86, 87, 88, 89, 91, 92] {
            #expect(KeyCodes.name(for: code)?.hasPrefix("kp") == true)
        }
    }

    @Test("lone modifier table: names and side bits")
    func loneTable() {
        let expected: [Int64: (String, UInt64)] = [
            54: ("rcmd", 0x10), 61: ("ropt", 0x40), 55: ("lcmd", 0x08), 58: ("lopt", 0x20),
            59: ("lctrl", 0x01), 56: ("lshift", 0x02), 60: ("rshift", 0x04), 62: ("rctrl", 0x2000),
        ]
        #expect(KeyCodes.loneByCode.count == expected.count)
        for (code, (name, bit)) in expected {
            #expect(KeyCodes.loneByCode[code]?.name == name)
            #expect(KeyCodes.loneByCode[code]?.bit == bit)
            #expect(KeyCodes.heldModifierBits & bit == bit)
            #expect(KeyCodes.isKnownKey(name))
        }
        #expect(KeyCodes.heldModifierBits & 0x80_0000 != 0)  // Fn
    }

    @Test("held modifier bits are the lone modifiers' side bits plus Fn")
    func heldModifierBitsValue() {
        #expect(KeyCodes.heldModifierBits == 0x01 | 0x02 | 0x04 | 0x08 | 0x10 | 0x20 | 0x40 | 0x2000 | 0x80_0000)
    }

    @Test("isFunctionKey, mouseButton, isKnownKey")
    func keyKinds() {
        #expect(KeyCodes.isFunctionKey("f1") && KeyCodes.isFunctionKey("f20"))
        #expect(!KeyCodes.isFunctionKey("f0") && !KeyCodes.isFunctionKey("f21") && !KeyCodes.isFunctionKey("fn"))
        #expect(KeyCodes.mouseButton("btn1") == 1 && KeyCodes.mouseButton("btn12") == 12)
        #expect(KeyCodes.mouseButton("btn0") == nil && KeyCodes.mouseButton("btnx") == nil)
        for name in ["s", "f20", "kp1", "help", "key110", "btn3", "rcmd", "lshift"] {
            #expect(KeyCodes.isKnownKey(name), "\(name)")
        }
        for name in ["foo", "btnx", "btn0", "f21", "key114", "numpad1", "key128"] {
            #expect(!KeyCodes.isKnownKey(name), "\(name)")
        }
    }

    @Test(
        "displayName and Hotkey.display",
        arguments: [
            ("ctrl+opt+k", "⌃ ⌥ K"),
            ("btn5", "Mouse button 5"),
            ("cmd+btn4", "⌘ Mouse button 4"),
            ("rcmd", "Right ⌘"),
            ("ropt", "Right ⌥"),
            ("lcmd", "Left ⌘"),
            ("key110", "Key 110"),
            ("f5", "F5"),
            ("cmd+space", "⌘ Space"),
            ("shift+cmd+left", "⇧ ⌘ ←"),
            ("ctrl+opt+shift+cmd+fn+a", "⌃ ⌥ ⇧ ⌘ fn A"),
            ("opt+kp1", "⌥ Keypad 1"),
            ("opt+kpenter", "⌥ Keypad Enter"),
            ("cmd+help", "⌘ Help"),
            ("opt+return", "⌥ Return"),
        ])
    func display(input: String, expected: String) {
        #expect(Hotkey(input)?.display == expected)
    }

    @Test("displayName of bare names")
    func displayName() {
        #expect(KeyCodes.displayName("k") == "K")
        #expect(KeyCodes.displayName("esc") == "Esc")
        #expect(KeyCodes.displayName("btn3") == "Mouse button 3")
        #expect(KeyCodes.displayName("key52") == "Key 52")
        #expect(KeyCodes.displayName("rctrl") == "Right ⌃")
        #expect(KeyCodes.displayName("kp+") == "Keypad +")
    }

    // MARK: - Media keys

    @Test("media keys: names, NX key types, known to the parser, display names")
    func mediaKeys() {
        let expected: [String: (Int32, String)] = [
            "volumeup": (0, "Volume Up"), "volumedown": (1, "Volume Down"), "brightnessup": (2, "Brightness Up"),
            "brightnessdown": (3, "Brightness Down"), "mute": (7, "Mute"), "playpause": (16, "Play/Pause"),
            "nexttrack": (17, "Next Track"), "prevtrack": (18, "Previous Track"),
        ]
        #expect(KeyCodes.mediaKeys.count == expected.count)
        for (name, (nx, shown)) in expected {
            #expect(KeyCodes.mediaKeys[name] == nx, "\(name)")
            #expect(KeyCodes.isMediaKey(name))
            #expect(KeyCodes.isKnownKey(name))
            #expect(Hotkey(name)?.key == name)
            #expect(Hotkey(name.uppercased())?.string == name)
            #expect(KeyCodes.displayName(name) == shown)
        }
        #expect(!KeyCodes.isMediaKey("esc") && !KeyCodes.isMediaKey("f1") && !KeyCodes.isMediaKey("volume"))
    }
}
