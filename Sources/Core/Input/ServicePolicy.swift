import Foundation

// MARK: - Service policy
/// Whether the key/mouse interception service runs, and what to do when the user, macOS or a permission change
/// says something. Pure: KeyInterceptor feeds it facts (the permission check result is measured outside) and
/// applies the state it returns. Why: a filtering tap kept after the Accessibility permission is gone freezes
/// every click and key system-wide, so it must be torn down, never blindly re-enabled.
struct ServicePolicy: Equatable {
    enum State: Equatable {
        case running
        case stoppedByUser
        case noPermission
        /// Paused after too many system disables; runs again at `until`.
        case paused(until: Date)

        var isRunning: Bool { self == .running }
    }

    /// What KeyInterceptor should do with a tap macOS disabled.
    enum DisableAction: Equatable { case reenable, stop }

    static let maxReenables = 3
    static let reenableWindow: TimeInterval = 60
    static let pauseLength: TimeInterval = 30

    private(set) var state: State = .noPermission
    private var reenables: [Date] = []

    /// Launch, or the user's Start: runs only with the permission.
    mutating func start(permissionOK: Bool) {
        state = permissionOK ? .running : .noPermission
        reenables = []
    }

    /// The user's Stop.
    mutating func userStop() { state = .stoppedByUser }

    /// The permissions changed somewhere (TCC notification), with the fresh check's result.
    /// A user stop is never undone here; a missing permission stops a running or paused service.
    mutating func permissionsChanged(permissionOK: Bool) {
        switch state {
        case .stoppedByUser: return
        case .noPermission: if permissionOK { start(permissionOK: true) }
        case .running, .paused: if !permissionOK { state = .noPermission }
        }
    }

    /// macOS disabled the running tap (timeout or user input), or the watchdog found it disabled.
    mutating func tapDisabled(at now: Date, permissionOK: Bool) -> DisableAction {
        guard state.isRunning else { return .stop }
        guard permissionOK else { state = .noPermission; return .stop }
        reenables = reenables.filter { now.timeIntervalSince($0) < ServicePolicy.reenableWindow }
        if reenables.count >= ServicePolicy.maxReenables {
            state = .paused(until: now.addingTimeInterval(ServicePolicy.pauseLength))
            reenables = []
            return .stop
        }
        reenables.append(now)
        return .reenable
    }

    /// Periodic check: a pause that is over runs again if the permission is fine.
    /// Returns true when the state changed.
    mutating func tick(at now: Date, permissionOK: () -> Bool) -> Bool {
        guard case .paused(let until) = state, now >= until else { return false }
        start(permissionOK: permissionOK())
        return true
    }
}
