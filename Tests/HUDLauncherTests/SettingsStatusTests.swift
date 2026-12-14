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

    @Test("banner: a file that is not JSON is told plainly, with its line when known")
    func bannerNotJSON() {
        let text = SettingsController.bannerText(
            problems: [ConfigStore.notJSONPrefix + "Unexpected character 'o' around line 3, column 5."],
            colorProblems: 0, unknownTypes: 0)
        #expect(text?.hasPrefix("The config file is not valid JSON (line 3): the last good config is in use.") == true)
        #expect(text?.contains("skipped") == false)
        let noLine = SettingsController.bannerText(
            problems: [ConfigStore.notJSONPrefix + "Unexpected end of file."], colorProblems: 0, unknownTypes: 0)
        #expect(noLine?.hasPrefix("The config file is not valid JSON: ") == true)
    }

    @Test("banner: skipped entries, unknown types, nothing to say")
    func bannerCounts() {
        #expect(SettingsController.bannerText(problems: [], colorProblems: 0, unknownTypes: 0) == nil)
        let skipped = SettingsController.bannerText(
            problems: ["HUD command 2 could not be read"], colorProblems: 0, unknownTypes: 0)
        #expect(skipped?.hasPrefix("1 entry in the config could not be read and was skipped.") == true)
        let unknown = SettingsController.bannerText(problems: [], colorProblems: 0, unknownTypes: 2)
        #expect(unknown?.hasPrefix("2 entries have a type this version does not know: their keys do nothing") == true)
        #expect(unknown?.contains("backup") == false)
    }

    @Test("removing the last trigger warns that the HUD can no longer be opened; another trigger left, it does not")
    func removeLastTrigger() {
        let last = GeneralSection.removeTriggerText("opt+s", others: [])
        #expect(last.info.hasPrefix("This is the last trigger: without one, the HUD cannot be opened"))
        #expect(last.info.contains("Global keys keep working"))
        #expect(GeneralSection.removeTriggerText("opt+s", others: [""]).info.hasPrefix("This is the last"))
        let notLast = GeneralSection.removeTriggerText("opt+s", others: ["btn5"])
        #expect(notLast.info == "It no longer opens the HUD once you save.")
        #expect(notLast.title.hasPrefix("Remove trigger"))
    }
}
