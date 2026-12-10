import CoreGraphics
import Foundation

// MARK: - Binding matcher
/// What the interceptor should do on the main thread after an event was matched.
enum BindingAction: Equatable {
    case showHUD, closeHUD, runHUDCommand(HUDCommand), runGlobalKey(HUDCommand)
}

/// The pure decision part of KeyInterceptor: given plain event values, decides whether an event is
/// swallowed and which action (if any) runs, or - while Settings records a hotkey - what was recorded.
/// It holds no CGEvent, tap or UI; KeyInterceptor keeps one instance under its lock and feeds it values
/// read from the CGEvent.
struct BindingMatcher {
    /// An input event reduced to the values the decision depends on.
    enum Event {
        case keyDown(code: Int64, isRepeat: Bool, flags: CGEventFlags)
        case keyUp(code: Int64)
        /// Mouse button 3 and up; `button` is CG's 0-based number (2 = middle = `btn3`).
        case mouseDown(button: Int64, flags: CGEventFlags)
        case mouseUp(button: Int64)
        /// A modifier went down or up; `flags` are the raw event flags, device side bits included.
        case flagsChanged(code: Int64, flags: UInt64)
        /// A left or right click, or a scroll: always passed; only ends a lone-modifier press
        /// (⌘+click is not "right ⌘ alone").
        case click
        case scroll
        case other
    }

    typealias Decision = (swallow: Bool, action: BindingAction?)

    /// What a recording reports: a preview of held modifiers, a refused press (recording goes on),
    /// or its single end.
    enum RecordEvent: Equatable {
        case preview(String)
        case refused(Hotkey, String)
        case recorded(Hotkey)
        case cancelled
        case timedOut
        /// The tap cannot see keys now (Secure Input); recording goes on (mouse buttons still work).
        case unavailable(String)
        var ends: Bool {
            switch self {
            case .recorded, .cancelled, .timedOut: return true
            case .preview, .refused, .unavailable: return false
            }
        }
    }

    struct Recording {
        let id: Int
        let started: Date
        /// Why a press cannot be recorded for this field (nil: it can).
        let refusal: (Hotkey) -> String?
    }

    static let recordTimeout: TimeInterval = 15

    var triggers: [Hotkey] = []
    var globalCommands: [(Hotkey, GlobalKey)] = []
    var hudItems: [(Hotkey, HUDCommand)] = []
    var isHUDOpen = false
    private(set) var recording: Recording?
    /// What the last event reported for the recording `id` (drained by the caller after each call).
    private(set) var recordEvent: (id: Int, event: RecordEvent)?
    /// Keys and buttons whose press was swallowed: their repeats and release are swallowed too.
    private(set) var swallowedKeys = Set<Int64>()
    private(set) var swallowedButtons = Set<Int64>()
    /// The lone modifier key pressed with nothing else held, while nothing else was pressed.
    private var loneCandidate: Int64?

    var isRecording: Bool { recording != nil }

    /// Decision for an event seen by the event tap.
    mutating func handle(_ event: Event) -> Decision {
        recordEvent = nil
        if recording != nil { return record(event) }
        switch event {
        case .mouseDown(let button, let flags):
            loneCandidate = nil
            return decideMouseDown(button: button, flags: flags)
        case .mouseUp(let button): return (swallowedButtons.remove(button) != nil, nil)
        case .keyDown(let code, let isRepeat, let flags):
            loneCandidate = nil
            return decideKeyDown(code: code, isRepeat: isRepeat, flags: flags)
        case .keyUp(let code): return (swallowedKeys.remove(code) != nil, nil)
        case .flagsChanged(let code, let flags):
            // Never swallowed, so modifiers never get stuck.
            guard let lone = loneRelease(code: code, flags: flags) else { return (false, nil) }
            return (false, decidePress(lone, isRepeat: false)?.action)
        case .click, .scroll:
            loneCandidate = nil
            return (false, nil)
        case .other: return (false, nil)
        }
    }

    /// Key press delivered by a Carbon hotkey or by the HUD window itself (tap didn't see it).
    mutating func handleFallback(_ hotkey: Hotkey) -> BindingAction? {
        recording != nil ? nil : decidePress(hotkey, isRepeat: false)?.action
    }

    // MARK: - Recording
    /// Starts recording for field `id`; a recording still running is ended as cancelled (returned).
    mutating func startRecording(
        id: Int, at now: Date, refusal: @escaping (Hotkey) -> String?
    ) -> (id: Int, event: RecordEvent)? {
        let replaced = recording.map { (id: $0.id, event: RecordEvent.cancelled) }
        recording = Recording(id: id, started: now, refusal: refusal)
        loneCandidate = nil
        return replaced
    }

    /// Ends recording `id` as cancelled if it is still running; the end, once.
    mutating func cancelRecording(id: Int) -> (id: Int, event: RecordEvent)? {
        guard recording?.id == id else { return nil }
        recording = nil
        return (id, .cancelled)
    }

    /// Ends the recording as timed out if `recordTimeout` passed since it STARTED (typing must never keep a
    /// forgotten recording alive); the end, once.
    mutating func expireRecording(at now: Date) -> (id: Int, event: RecordEvent)? {
        guard let r = recording, now.timeIntervalSince(r.started) >= BindingMatcher.recordTimeout else { return nil }
        recording = nil
        return (r.id, .timedOut)
    }

    private mutating func record(_ event: Event) -> Decision {
        guard let r = recording else { return (false, nil) }
        switch event {
        case .keyDown(let code, let isRepeat, let flags):
            loneCandidate = nil
            swallowedKeys.insert(code)
            if isRepeat { return (true, nil) }
            let pressed = Hotkey(key: KeyCodes.nameOrCode(for: code), flags: flags)
            if pressed.key == "esc" && pressed.modifiers.subtracting(["fn"]).isEmpty {
                end(r, .cancelled)
            } else {
                offer(pressed, r)
            }
            return (true, nil)
        case .keyUp(let code):
            return (swallowedKeys.remove(code) != nil, nil)
        case .mouseDown(let button, let flags):
            loneCandidate = nil
            swallowedButtons.insert(button)
            offer(Hotkey(key: "btn\(button + 1)", flags: flags), r)
            return (true, nil)
        case .mouseUp(let button):
            return (swallowedButtons.remove(button) != nil, nil)
        case .flagsChanged(let code, let flags):
            recordEvent = (r.id, .preview(BindingMatcher.modifierPreview(flags: flags)))
            if let lone = loneRelease(code: code, flags: flags) { offer(lone, r) }
            return (false, nil)
        case .click, .scroll:
            loneCandidate = nil
            return (false, nil)  // the click on Record or Cancel must reach Settings
        case .other:
            return (false, nil)
        }
    }

    private mutating func offer(_ pressed: Hotkey, _ r: Recording) {
        if let reason = r.refusal(pressed) {
            recordEvent = (r.id, .refused(pressed, reason))
        } else {
            end(r, .recorded(pressed))
        }
    }

    private mutating func end(_ r: Recording, _ event: RecordEvent) {
        recording = nil
        recordEvent = (r.id, event)
    }

    /// `⌃ ⌥ …` for the held modifiers; empty when none.
    static func modifierPreview(flags: UInt64) -> String {
        let f = CGEventFlags(rawValue: flags)
        // fn is not shown.
        let parts = Hotkey.modifierTable.filter { $0.name != "fn" && f.contains($0.cgFlag) }.map { $0.symbol }
        return parts.isEmpty ? "" : (parts + ["…"]).joined(separator: " ")
    }

    // MARK: - Lone modifiers
    /// Tracks a side modifier pressed alone; on its release while still alone, the lone hotkey (`rcmd` ...).
    private mutating func loneRelease(code: Int64, flags: UInt64) -> Hotkey? {
        guard let (name, bit) = KeyCodes.loneByCode[code] else {
            loneCandidate = nil  // Fn, Caps Lock: not lone triggers, and the lone one is no longer alone
            return nil
        }
        if flags & bit != 0 {
            let othersHeld = flags & KeyCodes.heldModifierBits & ~bit != 0
            loneCandidate = othersHeld ? nil : code
            return nil
        }
        guard loneCandidate == code else { return nil }
        loneCandidate = nil
        return Hotkey(modifiers: [], key: name)
    }

    // MARK: - Matching
    private mutating func decideMouseDown(button: Int64, flags: CGEventFlags) -> Decision {
        // A down we pass means any stale entry (its up was never seen) must not eat the next up.
        swallowedButtons.remove(button)
        if button < 2 { return (false, nil) }  // only middle (btn3) and extra buttons can be bound
        guard let decision = decidePress(Hotkey(key: "btn\(button + 1)", flags: flags), isRepeat: false) else {
            return (false, nil)
        }
        swallowedButtons.insert(button)
        return decision
    }

    private mutating func decideKeyDown(code: Int64, isRepeat: Bool, flags: CGEventFlags) -> Decision {
        // Repeats of a press we swallowed (a fired trigger, or a press recorded in Settings) stay swallowed,
        // whatever the modifiers are now; its keyUp is swallowed by the same entry.
        if isRepeat && swallowedKeys.contains(code) { return (true, nil) }
        let pressed = Hotkey(key: KeyCodes.nameOrCode(for: code), flags: flags)
        guard let (swallow, action) = decidePress(pressed, isRepeat: isRepeat) else {
            swallowedKeys.remove(code)  // drop a stale entry so this key's up passes through
            return (false, nil)
        }
        // Only a first press claims the key's up: a repeat swallowed here belongs to a press that reached the app
        // (a key held when the HUD opened), and that app must still see it released.
        if swallow {
            if !isRepeat { swallowedKeys.insert(code) }
        } else {
            swallowedKeys.remove(code)
        }
        return (swallow, action)
    }

    /// Shared press logic for keys, lone modifiers and the fallback paths.
    /// Returns nil when the press is not ours and should pass through.
    private mutating func decidePress(_ pressed: Hotkey, isRepeat: Bool) -> Decision? {
        if isHUDOpen {
            if isRepeat { return (true, nil) }
            if triggers.contains(pressed) { isHUDOpen = false; return (true, .closeHUD) }
            if let item = hudItems.first(where: { $0.0 == pressed })?.1 {
                isHUDOpen = false
                return (true, .runHUDCommand(item))
            }
            if pressed.key == "esc" { isHUDOpen = false; return (true, .closeHUD) }
            return (true, nil)  // HUD is modal: swallow everything else
        }
        if triggers.contains(pressed) {
            if isRepeat { return (true, nil) }
            isHUDOpen = true
            return (true, .showHUD)
        }
        if let cmd = globalCommands.first(where: { $0.0 == pressed })?.1 {
            if isRepeat { return (true, nil) }
            return (true, .runGlobalKey(BindingMatcher.hudCommand(from: cmd)))
        }
        return nil
    }

    static func hudCommand(from cmd: GlobalKey) -> HUDCommand {
        HUDCommand(key: "", label: cmd.label, type: cmd.type, value: cmd.value)
    }
}
