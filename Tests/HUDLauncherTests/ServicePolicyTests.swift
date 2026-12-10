import Foundation
import Testing
@testable import HUDLauncherCore

/// The interception service's state machine, fed plain facts. No event tap.
@Suite("Interception service (ServicePolicy)")
struct ServicePolicyTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    func running() -> ServicePolicy {
        var p = ServicePolicy()
        p.start(permissionOK: true)
        return p
    }

    @Test func userStopAndStart() {
        var p = running()
        #expect(p.state == .running)
        p.userStop()
        #expect(p.state == .stoppedByUser)
        p.start(permissionOK: true)
        #expect(p.state == .running)
    }

    @Test func startWithoutPermissionStaysStopped() {
        var p = ServicePolicy()
        p.start(permissionOK: false)
        #expect(p.state == .noPermission)
    }

    @Test func permissionLossStops() {
        var p = running()
        p.permissionsChanged(permissionOK: false)
        #expect(p.state == .noPermission)
    }

    @Test func permissionBackStarts() {
        var p = running()
        p.permissionsChanged(permissionOK: false)
        p.permissionsChanged(permissionOK: true)
        #expect(p.state == .running)
    }

    @Test func unrelatedPermissionChangeKeepsRunning() {
        var p = running()
        p.permissionsChanged(permissionOK: true)
        #expect(p.state == .running)
    }

    @Test func userStopSurvivesPermissionChange() {
        var p = running()
        p.userStop()
        p.permissionsChanged(permissionOK: true)
        #expect(p.state == .stoppedByUser)
        p.permissionsChanged(permissionOK: false)
        #expect(p.state == .stoppedByUser)
    }

    @Test func disableWithoutPermissionStops() {
        var p = running()
        do { let r = p.tapDisabled(at: t0, permissionOK: false); #expect(r == .stop) }
        #expect(p.state == .noPermission)
    }

    @Test func timeoutsCappedThenPause() {
        var p = running()
        for i in 0..<3 {
            do {
                let r = p.tapDisabled(at: t0.addingTimeInterval(Double(i)), permissionOK: true); #expect(r == .reenable)
            }
        }
        do { let r = p.tapDisabled(at: t0.addingTimeInterval(3), permissionOK: true); #expect(r == .stop) }
        #expect(p.state == .paused(until: t0.addingTimeInterval(33)))
        do { let r = p.tick(at: t0.addingTimeInterval(20), permissionOK: { true }); #expect(!r) }
        do { let r = p.tick(at: t0.addingTimeInterval(33), permissionOK: { true }); #expect(r) }
        #expect(p.state == .running)
        // The count starts over after the pause.
        do { let r = p.tapDisabled(at: t0.addingTimeInterval(34), permissionOK: true); #expect(r == .reenable) }
    }

    @Test func oldDisablesFallOutOfTheWindow() {
        var p = running()
        for i in 0..<3 {
            do {
                let r = p.tapDisabled(at: t0.addingTimeInterval(Double(i)), permissionOK: true); #expect(r == .reenable)
            }
        }
        do { let r = p.tapDisabled(at: t0.addingTimeInterval(61), permissionOK: true); #expect(r == .reenable) }
    }

    @Test func pauseEndsWithoutPermission() {
        var p = running()
        for i in 0..<4 { _ = p.tapDisabled(at: t0.addingTimeInterval(Double(i)), permissionOK: true) }
        do { let r = p.tick(at: t0.addingTimeInterval(40), permissionOK: { false }); #expect(r) }
        #expect(p.state == .noPermission)
    }

    @Test func permissionLossDuringPause() {
        var p = running()
        for i in 0..<4 { _ = p.tapDisabled(at: t0.addingTimeInterval(Double(i)), permissionOK: true) }
        p.permissionsChanged(permissionOK: false)
        #expect(p.state == .noPermission)
    }

    @Test func disableWhileStoppedSaysStop() {
        var p = running()
        p.userStop()
        do { let r = p.tapDisabled(at: t0, permissionOK: true); #expect(r == .stop) }
        #expect(p.state == .stoppedByUser)
    }
}
