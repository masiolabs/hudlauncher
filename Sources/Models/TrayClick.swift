import Foundation

// MARK: - Tray click
/// What a click on the menu-bar icon does. While one of our windows (Settings, Welcome, About) is open the app is
/// regular, and over another app's full-screen Space macOS then never shows the tray menu: the menu opens off screen.
/// So when a window of ours is open but none of them can be seen where the user is (another Space, or minimized),
/// the click brings that window forward, and macOS switches to its Space; otherwise the menu shows.
enum TrayClick: Equatable {
    case showMenu
    /// Bring forward the window at this index of the list given to `decide`.
    case bringForward(Int)

    struct Window: Equatable {
        var onActiveSpace: Bool
        var minimized: Bool
    }

    /// `windows`: our open windows, front-most first.
    static func decide(_ windows: [Window]) -> TrayClick {
        if windows.isEmpty || windows.contains(where: { $0.onActiveSpace && !$0.minimized }) { return .showMenu }
        return .bringForward(0)
    }
}
