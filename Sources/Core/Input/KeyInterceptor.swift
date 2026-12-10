import Cocoa
import Carbon
import notify

// MARK: - Key interceptor
/// Owns the CGEventTap. The tap runs on its own thread so that a busy main thread
/// (launching apps, building the HUD) can never make macOS disable it by timeout.
/// All decisions inside the tap callback are made from a lock-protected snapshot;
/// UI work is dispatched to the main thread.
final class KeyInterceptor {
    struct Status: Equatable {
        var service: ServicePolicy.State = .noPermission
        var tapActive = false
        var secureInput = false
        /// Human-readable guess of who holds Secure Keyboard Input (the PID macOS reports is unreliable).
        var secureInputSuspect: String?
    }

    /// A matched binding, delivered on the main thread; the app controller runs it.
    var onAction: ((BindingAction) -> Void)?
    /// Whether the HUD window is on screen (the HUD itself is not this class's business).
    var isHUDVisible: () -> Bool = { false }
    /// The service went off while the HUD was open: close it (and give focus back).
    var onForceCloseHUD: (() -> Void)?
    var onStatusChange: ((Status) -> Void)?
    private(set) var status = Status()
    private var statusPublished = false

    private let lock = NSLock()
    private var matcher = BindingMatcher()  // decision state, guarded by lock
    private var eventTap: CFMachPort?  // guarded by lock
    private var listenTap: CFMachPort?  // guarded by lock: left/right clicks and scroll, listen-only
    private var tapRunLoop: CFRunLoop?  // guarded by lock
    /// Main thread: whether the interception service should run (see ServicePolicy). The tap thread follows `wantTaps`.
    private var policy = ServicePolicy()
    private let serviceCondition = NSCondition()
    private var wantTaps = false  // guarded by serviceCondition
    private var tccToken: Int32 = NOTIFY_TOKEN_INVALID
    private var tccCheckScheduled = false
    private var tapThread: Thread?
    private var watchdog: Timer?
    private let carbon = CarbonHotkeys()
    private var carbonHotkeys: [Hotkey] = []

    /// How often the main thread checks the tap's health and the permission.
    private static let watchdogInterval: TimeInterval = 3
    /// TCC changes come in a burst; the permission is checked this long after the first notification.
    private static let permissionCheckDelay: TimeInterval = 0.05
    /// Wait before trying again when the tap thread cannot create the tap.
    private static let tapRetryDelay: TimeInterval = 2
    /// How often a running recording is checked for its timeout.
    private static let recordCheckInterval: TimeInterval = 1

    var isHUDOpen: Bool { lock.withLock { matcher.isHUDOpen } }

    init() {
        carbon.onPress = { [weak self] hotkey in
            if ActionRunner.recentlyPostedKeys {
                Log.debug("Carbon hotkey ignored (synthetic): \(hotkey.string)")
                return
            }
            self?.handleFallbackKey(hotkey)
        }
    }

    // MARK: - Configuration
    /// What the last `updateConfig` armed from: the same config again changes nothing and logs nothing.
    private var lastConfig: (triggers: [String], items: [HUDCommand], globalCommands: [GlobalKey])?

    func updateConfig(global: GlobalConfig, items: [HUDCommand], globalCommands: [GlobalKey]) {
        if let last = lastConfig, last.triggers == global.triggers, last.items == items,
            last.globalCommands == globalCommands
        {
            return
        }
        lastConfig = (global.triggers, items, globalCommands)
        let armed = BindingRules.arm(triggers: global.triggers, globalCommands: globalCommands, items: items)
        for p in armed.problems { Log.warning("Not armed: «\(p.text)» (\(p.owner)): \(p.reason)") }
        lock.withLock {
            matcher.triggers = armed.triggers
            matcher.globalCommands = armed.globalCommands
            matcher.hudItems = armed.hudItems
        }
        carbonHotkeys = armed.triggers + armed.globalCommands.map { $0.0 }
        if policy.state.isRunning, !lock.withLock({ matcher.isRecording }) { carbon.register(carbonHotkeys) }
    }

    func setHUDOpen(_ open: Bool) { lock.withLock { matcher.isHUDOpen = open } }

    // MARK: - Recording (main thread)
    /// Where recording events go: (field id, event). Set by Settings.
    var onRecordEvent: ((Int, BindingMatcher.RecordEvent) -> Void)?
    private var recordTimer: Timer?
    private var nextRecordingID = 1

    /// Starts recording the next press through the tap; returns the recording's id. While it runs no binding
    /// fires. Ends with exactly one of recorded / cancelled / timedOut via `onRecordEvent`.
    @discardableResult
    func startRecording(refusal: @escaping (Hotkey) -> String?) -> Int {
        let id = nextRecordingID
        nextRecordingID += 1
        let replaced = lock.withLock { matcher.startRecording(id: id, at: Date(), refusal: refusal) }
        carbon.register([])
        Log.debug("Recording a hotkey (#\(id))")
        if let r = replaced { deliver(r) }
        if let reason = KeyInterceptor.recordingUnavailable(
            service: policy.state, secureInput: SecureInput.isOn, suspect: SecureInput.suspect)
        {
            // After this call returns: the field learns its recording id from the return value.
            DispatchQueue.main.async { [weak self] in self?.deliver((id, .unavailable(reason))) }
        }
        recordTimer?.invalidate()
        recordTimer = Timer.scheduledTimer(withTimeInterval: KeyInterceptor.recordCheckInterval, repeats: true) {
            [weak self] _ in
            guard let self = self else { return }
            if let ended = self.lock.withLock({ self.matcher.expireRecording(at: Date()) }) { self.deliver(ended) }
        }
        return id
    }

    /// Why a recording started now cannot see keys, if it cannot: the service is not running (no tap at all), or
    /// another app holds Secure Keyboard Input (`suspect` names it, asked only then).
    static func recordingUnavailable(
        service: ServicePolicy.State, secureInput: Bool, suspect: () -> String?
    ) -> String? {
        switch service {
        case .stoppedByUser:
            return "The service is stopped: nothing can be recorded. Start Service is in the menu bar icon's menu."
        case .noPermission:
            return "No Accessibility permission: nothing can be recorded until it is granted."
        case .paused:
            return "The service is paused for a moment: try again in a few seconds."
        case .running:
            guard secureInput else { return nil }
            let who = suspect() ?? "another app"
            return
                "Secure Input is on (\(who)): macOS hides keys from HUD Launcher until it is released. Mouse buttons still work."
        }
    }

    /// Ends recording `id` as cancelled (Settings' Cancel, or the field went away).
    func cancelRecording(id: Int) {
        if let ended = lock.withLock({ matcher.cancelRecording(id: id) }) { deliver(ended) }
    }

    private func deliver(_ r: (id: Int, event: BindingMatcher.RecordEvent)) {
        if r.event.ends && !lock.withLock({ matcher.isRecording }) {
            recordTimer?.invalidate(); recordTimer = nil
            if policy.state.isRunning { carbon.register(carbonHotkeys) }
            Log.debug("Recording #\(r.id) ended: \(r.event)")
        }
        onRecordEvent?(r.id, r.event)
    }

    // MARK: - Lifecycle
    /// Sets up the tap thread, the watchdog and the permission watch, then starts the service if a filtering tap
    /// can be created (it cannot without Accessibility: the service then waits for the permission).
    func launch() {
        Log.debug("Starting the interceptor")
        let thread = Thread { [weak self] in self?.tapThreadMain() }
        thread.name = "hudlauncher.eventtap"
        thread.qualityOfService = .userInteractive
        tapThread = thread
        thread.start()

        watchdog = Timer.scheduledTimer(withTimeInterval: KeyInterceptor.watchdogInterval, repeats: true) {
            [weak self] _ in self?.checkHealth()
        }
        let wsCenter = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification,
            NSWorkspace.screensDidWakeNotification,
        ] {
            wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                Log.debug("\(note.name.rawValue): checking the event tap")
                self?.checkHealth()
            }
        }
        // tccd posts this after every write to the permission database, both ways, ~50 ms after the change. In a
        // running process AXIsProcessTrusted() stays cached after a revoke, so the check is a real tap creation.
        notify_register_dispatch("com.apple.tcc.access.changed", &tccToken, DispatchQueue.main) { [weak self] _ in
            self?.schedulePermissionCheck()
        }
        policy.start(permissionOK: KeyInterceptor.canCreateFilteringTap())
        if policy.state == .noPermission { Log.warning("No Accessibility permission, waiting for it to be granted") }
        apply()
    }

    var serviceState: ServicePolicy.State { policy.state }

    /// The tray's Start service.
    func startService() {
        policy.start(permissionOK: KeyInterceptor.canCreateFilteringTap())
        Log.info(policy.state.isRunning ? "Service started" : "Service not started: no Accessibility permission")
        apply()
    }

    /// The tray's Stop service.
    func stopService() {
        policy.userStop()
        Log.info("Service stopped by the user")
        apply()
    }

    /// Whether a new filtering tap can be created right now: nil without Accessibility, also right after a revoke,
    /// when every in-process permission flag still says yes.
    ///
    /// AXIsProcessTrusted() is asked first and is the whole answer when it says no: a tap creation by an app that
    /// was never allowed makes macOS show its own "Accessibility Access (Events)" window, which at the first launch
    /// hid behind Welcome. AXIsProcessTrusted() shows nothing and turns true as soon as the user allows the app; it is
    /// only wrong the other way (still true after a revoke), which the tap creation below catches.
    static func canCreateFilteringTap() -> Bool {
        guard AXIsProcessTrusted() else { return false }
        guard
            let probe = CGEvent.tapCreate(
                tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                eventsOfInterest: CGEventMask(1 << CGEventType.keyDown.rawValue),
                callback: { _, _, event, _ in Unmanaged.passUnretained(event) },
                userInfo: nil)
        else { return false }
        CFMachPortInvalidate(probe)
        return true
    }

    /// Several TCC writes come in a burst; check once after it.
    private func schedulePermissionCheck() {
        guard !tccCheckScheduled else { return }
        tccCheckScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + KeyInterceptor.permissionCheckDelay) { [weak self] in
            guard let self = self else { return }
            self.tccCheckScheduled = false
            let before = self.policy.state
            self.policy.permissionsChanged(permissionOK: KeyInterceptor.canCreateFilteringTap())
            if self.policy.state != before {
                Log.warning(
                    self.policy.state == .noPermission
                        ? "Accessibility permission lost: service stopped, input untouched"
                        : "Accessibility permission back: service started")
                self.apply()
            }
        }
    }

    /// Makes the taps, the fallback hotkeys and the HUD follow the policy's state; publishes the status.
    private func apply() {
        let run = policy.state.isRunning
        serviceCondition.lock()
        let changed = wantTaps != run
        wantTaps = run
        if run { serviceCondition.signal() }
        serviceCondition.unlock()
        if !run {
            // Off at once: a filtering tap left enabled after Accessibility is revoked freezes all keyboard and
            // mouse input system-wide.
            let (tap, listen, runLoop) = lock.withLock { (eventTap, listenTap, tapRunLoop) }
            if let tap = tap { CGEvent.tapEnable(tap: tap, enable: false) }
            if let listen = listen { CGEvent.tapEnable(tap: listen, enable: false) }
            if let runLoop = runLoop { CFRunLoopStop(runLoop) }
            carbon.register([])
            if isHUDOpen || isHUDVisible() { onForceCloseHUD?() }
        } else if changed, !lock.withLock({ matcher.isRecording }) {
            carbon.register(carbonHotkeys)
        }
        checkHealth()
    }

    private func tapThreadMain() {
        while true {
            serviceCondition.lock()
            while !wantTaps { serviceCondition.wait() }
            serviceCondition.unlock()

            // Keys, modifiers and mouse buttons 3+ go through the filtering tap (they may be swallowed).
            let mask: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, .otherMouseDown, .otherMouseUp]
            let eventMask = mask.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
            let refcon = Unmanaged.passUnretained(self).toOpaque()
            let tap = CGEvent.tapCreate(
                tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                eventsOfInterest: eventMask,
                callback: { _, type, event, refcon in
                    let interceptor = Unmanaged<KeyInterceptor>.fromOpaque(refcon!).takeUnretainedValue()
                    return interceptor.handleEvent(type: type, event: event)
                }, userInfo: refcon)

            guard let tap = tap else {
                Log.warning("Tap creation failed, checking the permission")
                DispatchQueue.main.async { self.schedulePermissionCheck() }
                Thread.sleep(forTimeInterval: KeyInterceptor.tapRetryDelay)
                continue
            }
            // Left/right clicks and scroll only end a lone-modifier press: a listen-only tap sees them without
            // being able to hold them, so the mouse never waits for the filter.
            let clickMask: [CGEventType] = [.leftMouseDown, .rightMouseDown, .scrollWheel]
            let listen = CGEvent.tapCreate(
                tap: .cghidEventTap, place: .tailAppendEventTap, options: .listenOnly,
                eventsOfInterest: clickMask.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) },
                callback: { _, type, event, refcon in
                    let interceptor = Unmanaged<KeyInterceptor>.fromOpaque(refcon!).takeUnretainedValue()
                    interceptor.handleListened(type: type)
                    return Unmanaged.passUnretained(event)
                }, userInfo: refcon)
            if listen == nil { Log.warning("Click listener could not be created; lone modifiers ignore clicks") }

            let runLoop = CFRunLoopGetCurrent()
            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            CFRunLoopAddSource(runLoop, source, .commonModes)
            let listenSource = listen.map { CFMachPortCreateRunLoopSource(kCFAllocatorDefault, $0, 0) }
            if let ls = listenSource { CFRunLoopAddSource(runLoop, ls, .commonModes) }
            CGEvent.tapEnable(tap: tap, enable: true)
            if let listen = listen { CGEvent.tapEnable(tap: listen, enable: true) }
            lock.withLock {
                eventTap = tap; listenTap = listen; tapRunLoop = runLoop
            }
            Log.info("Event tap ready")
            DispatchQueue.main.async { self.checkHealth() }

            // Stopped by apply() (service off) or recreateTap(); a stop that came before the run loop started is
            // seen here.
            serviceCondition.lock(); let stillWanted = wantTaps; serviceCondition.unlock()
            if stillWanted { CFRunLoopRun() }

            CGEvent.tapEnable(tap: tap, enable: false)
            CFRunLoopRemoveSource(runLoop, source, .commonModes)
            CFMachPortInvalidate(tap)
            if let listen = listen, let ls = listenSource {
                CFRunLoopRemoveSource(runLoop, ls, .commonModes)
                CFMachPortInvalidate(listen)
            }
            lock.withLock {
                eventTap = nil; listenTap = nil; tapRunLoop = nil
            }
            Log.info("Event tap torn down")
            DispatchQueue.main.async { self.checkHealth() }
        }
    }

    private func recreateTap() {
        if let runLoop = lock.withLock({ tapRunLoop }) { CFRunLoopStop(runLoop) }
    }

    /// The running tap was disabled by macOS (or found disabled): re-enable only if a tap can still be created,
    /// and only a few times (ServicePolicy); otherwise stop or pause the service.
    private func tapWasDisabled(_ why: String) {
        guard policy.state.isRunning, let tap = lock.withLock({ eventTap }), !CGEvent.tapIsEnabled(tap: tap) else {
            return
        }
        let permissionOK = KeyInterceptor.canCreateFilteringTap()
        switch policy.tapDisabled(at: Date(), permissionOK: permissionOK) {
        case .reenable:
            Log.warning("Event tap disabled (\(why)), re-enabling")
            CGEvent.tapEnable(tap: tap, enable: true)
            checkHealth()
        case .stop:
            if policy.state == .noPermission {
                Log.warning("Event tap disabled (\(why)) and no Accessibility permission: service stopped")
            } else {
                Log.warning(
                    "Event tap disabled (\(why)) too often: service paused for \(Int(ServicePolicy.pauseLength)) s")
            }
            apply()
        }
    }

    private func checkHealth() {
        // A pause that is over, or a permission that came back without a TCC notification we saw.
        if policy.tick(at: Date(), permissionOK: { KeyInterceptor.canCreateFilteringTap() }) {
            Log.info(policy.state.isRunning ? "Service resumed after the pause" : "Pause over, still no permission")
            apply(); return
        }
        if policy.state == .noPermission, KeyInterceptor.canCreateFilteringTap() {
            policy.permissionsChanged(permissionOK: true)
            Log.info("Accessibility permission granted: service started")
            apply(); return
        }

        let tap = lock.withLock { eventTap }
        var active = false
        if policy.state.isRunning, let tap = tap {
            if !CFMachPortIsValid(tap) {
                Log.warning("Event tap port invalid, recreating")
                recreateTap()
            } else if !CGEvent.tapIsEnabled(tap: tap) {
                tapWasDisabled("found disabled")
                return
            } else {
                active = true
            }
        }

        // Self-heal a modal state that lost its window.
        if isHUDOpen && !isHUDVisible() { setHUDOpen(false) }

        let secure = SecureInput.isOn
        let newStatus = Status(
            service: policy.state, tapActive: active, secureInput: secure,
            secureInputSuspect: secure ? SecureInput.suspect() : nil)
        if newStatus != status || !statusPublished {
            statusPublished = true
            if newStatus.secureInput != status.secureInput || newStatus.secureInputSuspect != status.secureInputSuspect
            {
                if newStatus.secureInput {
                    Log.warning(
                        "Secure Keyboard Input is on: keyboard triggers are blocked, mouse triggers still work")
                    Log.debug("Secure Keyboard Input likely held by \(newStatus.secureInputSuspect ?? "unknown")")
                } else {
                    Log.info("Secure Keyboard Input released")
                }
            }
            status = newStatus
            onStatusChange?(newStatus)
        }
    }

    // MARK: - Event handling (tap thread)
    private func handleEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // Never re-enabled here: if the permission was revoked, re-enabling would freeze all input.
            // tapWasDisabled checks the permission first.
            let why = type == .tapDisabledByTimeout ? "timeout" : "user input"
            DispatchQueue.main.async { self.tapWasDisabled(why) }
            return Unmanaged.passUnretained(event)
        }
        if event.getIntegerValueField(.eventSourceUserData) == ActionRunner.syntheticEventMarker {
            return Unmanaged.passUnretained(event)
        }

        let input: BindingMatcher.Event
        switch type {
        case .otherMouseDown:
            input = .mouseDown(button: event.getIntegerValueField(.mouseEventButtonNumber), flags: event.flags)
        case .otherMouseUp:
            input = .mouseUp(button: event.getIntegerValueField(.mouseEventButtonNumber))
        case .keyDown:
            input = .keyDown(
                code: event.getIntegerValueField(.keyboardEventKeycode),
                isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
                flags: event.flags)
        case .keyUp:
            input = .keyUp(code: event.getIntegerValueField(.keyboardEventKeycode))
        case .flagsChanged:
            input = .flagsChanged(code: event.getIntegerValueField(.keyboardEventKeycode), flags: event.flags.rawValue)
        default:
            input = .other
        }
        let (swallow, action, recorded) = lock.withLock {
            () -> (Bool, BindingAction?, (id: Int, event: BindingMatcher.RecordEvent)?) in
            let d = matcher.handle(input)
            return (d.swallow, d.action, matcher.recordEvent)
        }
        if let action = action { DispatchQueue.main.async { self.onAction?(action) } }
        if let recorded = recorded { DispatchQueue.main.async { self.deliver(recorded) } }
        return swallow ? nil : Unmanaged.passUnretained(event)
    }

    /// Listen-only tap (tap thread): clicks and scroll only end a lone-modifier press; nothing to swallow.
    private func handleListened(type: CGEventType) {
        let input: BindingMatcher.Event
        switch type {
        case .leftMouseDown, .rightMouseDown: input = .click
        case .scrollWheel: input = .scroll
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // A listen-only tap cannot hold input; turning it back on is harmless.
            if let listen = lock.withLock({ listenTap }) { CGEvent.tapEnable(tap: listen, enable: true) }
            return
        default: return
        }
        lock.withLock { _ = matcher.handle(input) }
    }

    // MARK: - Fallback paths (main thread)
    /// Key press delivered by a Carbon hotkey or by the HUD window itself (tap didn't see it).
    func handleFallbackKey(_ hotkey: Hotkey) {
        guard let action = lock.withLock({ matcher.handleFallback(hotkey) }) else { return }
        Log.info("Matched outside the event tap: \(hotkey.string)")
        onAction?(action)
    }
}
