import Testing
@testable import HUDLauncherCore

/// What the Settings window says about saving. Text only; no window.
@Suite("Settings save status")
struct SettingsStatusTests {
    @Test("a failed save is told with its reason and that the changes stay; a working save says nothing")
    func saveStatusText() {
        #expect(SettingsController.saveStatusText(nil) == "")
        let failed = SettingsController.saveStatusText("Permission denied.")
        #expect(failed.hasPrefix("Not saved: Permission denied."))
        #expect(failed.contains("stay"))
        #expect(SettingsController.saveStatusText("Permission denied").hasPrefix("Not saved: Permission denied. "))
    }
}
