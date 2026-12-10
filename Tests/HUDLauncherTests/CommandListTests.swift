import Testing
@testable import HUDLauncherCore

@Suite("Command list")
struct CommandListTests {
    static let items: [HUDCommand] = [
        HUDCommand(key: "x", label: "Echo", type: "shell", value: "echo hi", iconPath: nil),
        HUDCommand(
            key: "t", label: "Terminal", type: "app", value: "/nonexistent/Terminal.app", iconPath: "/tmp/t.png"),
        HUDCommand(key: "cmd+k", label: "Clear", type: "keys", value: "cmd+k", iconPath: nil),
        HUDCommand(key: "w", label: "Weird", type: "widget", value: "?", iconPath: nil),
        HUDCommand(key: "s", label: "Safari", type: "app", value: "/nonexistent/Safari.app", iconPath: nil),
        HUDCommand(key: "ctrl+opt+shift+cmd+u", label: "Uptime", type: "shell", value: "uptime", iconPath: nil),
        HUDCommand(key: "left", label: "Left half", type: "window", value: "left", iconPath: nil),
    ]

    @Test(
        "sections Apps, Windows, Shortcuts, Shell in that order, config order inside, unknown types last, empty omitted"
    )
    func groupsFollowHUD() {
        let groups = CommandList.groups(items: Self.items)
        #expect(groups.map(\.title) == ["Apps", "Windows", "Shortcuts", "Shell", "Other"])
        #expect(groups.map(\.type) == ["app", "window", "keys", "shell", "other"])
        #expect(groups[0].rows.map(\.index) == [1, 4])
        #expect(groups[1].rows.map(\.index) == [6])
        #expect(groups[2].rows.map(\.index) == [2])
        #expect(groups[3].rows.map(\.index) == [0, 5])
        #expect(groups[4].rows.map(\.label) == ["Weird"])
        #expect(
            groups[0].rows[0]
                == CommandRow(
                    index: 1, label: "Terminal", type: "app", value: "/nonexistent/Terminal.app",
                    key: "t", iconPath: "/tmp/t.png"))
        #expect(groups[0].rows[1].iconPath == nil)  // app not found

        let onlyShell = CommandList.groups(items: [Self.items[0]])
        #expect(onlyShell.map(\.title) == ["Shell"])
        #expect(CommandList.groups(items: []).isEmpty)
    }

    @Test("search matches name, value, key as written or as shown; trimmed and case-insensitive")
    func searchFilters() {
        func found(_ q: String) -> [String] {
            CommandList.groups(items: Self.items, search: q).flatMap(\.rows).map(\.label)
        }
        #expect(found("term") == ["Terminal"])  // name
        #expect(found("  ECHO hi ") == ["Echo"])  // value
        #expect(found("uptime") == ["Uptime"])
        #expect(found("cmd+k") == ["Clear"])  // key as written
        #expect(found("⌘ K") == ["Clear"])  // key as shown
        #expect(found("⌃⌥⇧⌘U") == ["Uptime"])  // compact display
        #expect(found("") == found("   "))
        #expect(found("").count == Self.items.count)
        #expect(found("nothing-matches").isEmpty)
        // Groups without a match are dropped.
        #expect(CommandList.groups(items: Self.items, search: "safari").map(\.title) == ["Apps"])
    }

    @Test("global commands: key is the trigger, app icon from the resolved app")
    func globalCommands() {
        let commands = [
            GlobalKey(trigger: "btn4", label: "Back", type: "keys", value: "cmd+["),
            GlobalKey(trigger: "f13", label: "Shell", type: "shell", value: "date"),
            GlobalKey(trigger: "f14", label: "Finder", type: "app", value: "/System/Library/CoreServices/Finder.app"),
        ]
        let groups = CommandList.groups(commands: commands)
        #expect(groups.map(\.title) == ["Apps", "Shortcuts", "Shell"])
        #expect(groups[0].rows[0].iconPath == "/System/Library/CoreServices/Finder.app")
        #expect(groups[1].rows[0].key == "btn4")
        #expect(groups[2].rows[0].iconPath == nil)
        #expect(
            CommandList.groups(commands: commands, search: "mouse button 4").flatMap(\.rows).map(\.label) == ["Back"])
    }

    @Test("a row built alone (a refresh after an edit) keeps the icon of an Open app entry without iconPath")
    func rowKeepsResolvedIcon() {
        let finder = "/System/Library/CoreServices/Finder.app"
        let item = HUDCommand(key: "f", label: "Finder", type: "app", value: finder, iconPath: nil)
        #expect(CommandList.row(index: 3, item).iconPath == finder)
        #expect(CommandList.row(index: 0, item) == CommandList.groups(items: [item])[0].rows[0])
    }

    @Test("action summary")
    func actionSummary() {
        #expect(CommandList.actionSummary(type: "app", value: "Safari") == "Open app")
        #expect(CommandList.actionSummary(type: "shell", value: "date") == "Run shell")
        #expect(CommandList.actionSummary(type: "keys", value: "cmd+shift+opt+ctrl+k") == "Press keys ⌃⌥⇧⌘K")
        #expect(CommandList.actionSummary(type: "keys", value: "cmd+space") == "Press keys ⌘Space")
        #expect(CommandList.actionSummary(type: "keys", value: "volumeup") == "Press keys Volume Up")
        #expect(CommandList.actionSummary(type: "keys", value: "") == "Press keys")
        #expect(CommandList.actionSummary(type: "widget", value: "x") == "widget")
    }

    @Test("each tab lists only its type, in config order, and counts them; unknown types are in no tab")
    func tabsSplitByType() {
        #expect(CommandList.tabs == [.app, .window, .keys, .shell])
        #expect(CommandList.rows(items: Self.items, tab: .app).map(\.index) == [1, 4])
        #expect(CommandList.rows(items: Self.items, tab: .window).map(\.index) == [6])
        #expect(CommandList.rows(items: Self.items, tab: .keys).map(\.index) == [2])
        #expect(CommandList.rows(items: Self.items, tab: .shell).map(\.index) == [0, 5])
        #expect(CommandList.counts(items: Self.items) == [.app: 2, .window: 1, .keys: 1, .shell: 2])
        #expect(CommandList.counts(items: []) == [.app: 0, .window: 0, .keys: 0, .shell: 0])
    }

    @Test("HUD commands opens on the tab used last, else the first with commands, else Apps")
    func initialTab() {
        #expect(CommandList.initialTab(items: Self.items, lastUsed: .shell) == .shell)
        #expect(CommandList.initialTab(items: Self.items, lastUsed: nil) == .app)
        let noApps = Self.items.filter { $0.type != "app" }
        #expect(CommandList.initialTab(items: noApps, lastUsed: nil) == .window)
        #expect(CommandList.initialTab(items: [], lastUsed: nil) == .app)
    }

    @Test("a row shows what its name does not say: window title, keys pressed, command start; nothing for apps")
    func rowDetail() {
        func row(_ label: String, _ type: String, _ value: String) -> CommandRow {
            CommandRow(index: 0, label: label, type: type, value: value, key: "", iconPath: nil)
        }
        #expect(CommandList.detail(row("2monitor down", "window", "display-down")) == "To display down")
        #expect(CommandList.detail(row("Left half", "window", "left")) == nil)
        #expect(CommandList.detail(row("Screenshot", "keys", "ctrl+shift+cmd+4")) == "⌃⇧⌘4")
        #expect(CommandList.detail(row("Up", "shell", "  brew update\nbrew upgrade")) == "brew update")
        #expect(CommandList.detail(row("Empty", "shell", "")) == nil)
        #expect(CommandList.detail(row("/bin/ls", "shell", "/bin/ls")) == nil)  // says nothing the name does not
        #expect(CommandList.detail(row("Safari", "app", "Safari")) == nil)
    }

    @Test("a new entry has the tab's type and no name; a window command starts as Left half, named so")
    func newEntryPerType() {
        let app = CommandList.newEntry(.app)
        #expect(app.type == "app" && app.label.isEmpty && app.key.isEmpty && app.value.isEmpty)
        #expect(CommandList.newEntry(.shell).type == "shell")
        #expect(CommandList.newEntry(.keys).type == "keys")
        let window = CommandList.newEntry(.window)
        #expect(window.type == "window" && window.value == "left" && window.label == "Left half")
    }

    @Test("a nameless entry is shown as Untitled, and an empty or old default name may be filled in")
    func untitledEntries() {
        #expect(CommandList.displayName("") == "Untitled")
        #expect(CommandList.displayName("  ") == "Untitled")
        #expect(CommandList.displayName("Safari") == "Safari")
        #expect(CommandList.isPlaceholderName(""))
        #expect(CommandList.isPlaceholderName("New command"))
        #expect(!CommandList.isPlaceholderName("Safari"))
    }
}
