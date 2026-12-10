import Cocoa
import Carbon

// MARK: - Carbon hotkeys (fallback)
/// System-registered hotkeys. They keep working while the CGEventTap is disabled or being recreated.
/// They do NOT get around Secure Keyboard Input: while another app holds it, macOS delivers hotkeys only to that
/// app (measured on macOS 27), so keyboard triggers are blocked then.
/// When the tap is healthy it swallows the key first, so these never double-fire.
final class CarbonHotkeys {
    /// The app's four-character code "CYBR", the same value that marks the events it posts.
    private static let signature = OSType(ActionRunner.syntheticEventMarker)
    var onPress: ((Hotkey) -> Void)?
    private var refs: [EventHotKeyRef] = []
    private var hotkeysByID: [UInt32: Hotkey] = [:]
    private var handlerRef: EventHandlerRef?

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event = event, let userData = userData else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let err = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
                guard err == noErr else { return err }
                let registry = Unmanaged<CarbonHotkeys>.fromOpaque(userData).takeUnretainedValue()
                guard let hotkey = registry.hotkeysByID[hotKeyID.id] else { return OSStatus(eventNotHandledErr) }
                registry.onPress?(hotkey)
                return noErr
            }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handlerRef)
        if status != noErr { Log.error("Carbon: InstallEventHandler failed (\(status))") }
    }

    func register(_ hotkeys: [Hotkey]) {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        hotkeysByID.removeAll()

        var nextID: UInt32 = 1
        for hotkey in Set(hotkeys) {
            guard let (code, mods) = CarbonHotkeys.carbonKey(for: hotkey) else { continue }
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                code, mods, EventHotKeyID(signature: CarbonHotkeys.signature, id: nextID),
                GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref = ref {
                refs.append(ref)
                hotkeysByID[nextID] = hotkey
                nextID += 1
            } else {
                Log.warning("Carbon: failed to register \(hotkey.string) (\(status))")
            }
        }
        Log.debug("Carbon: registered \(refs.count) fallback hotkey(s)")
    }

    /// The key code and Carbon modifier mask `hotkey` is registered with; nil for what Carbon cannot register:
    /// mouse buttons, anything with fn, and names without a key code (lone modifiers, media-only keys).
    static func carbonKey(for hotkey: Hotkey) -> (code: UInt32, mods: UInt32)? {
        guard !hotkey.isMouse, !hotkey.modifiers.contains("fn"), let code = KeyCodes.code(for: hotkey.key) else {
            return nil
        }
        let mods = hotkey.orderedModifiers.reduce(UInt32(0)) { $0 | $1.carbonMask }
        return (UInt32(code), mods)
    }
}
