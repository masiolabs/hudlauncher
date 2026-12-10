import Foundation

// MARK: - Action type
/// The known values of an entry's `type`. Entries keep `type` as the string from the file, so an unknown type
/// still loads, is written back as is and is logged when run; their `actionType` is nil.
enum ActionType: String, CaseIterable {
    case app, keys, shell, window

    /// The name in the Settings action picker ("Press keys").
    var title: String {
        switch self {
        case .app: return "Open app"
        case .keys: return "Press keys"
        case .shell: return "Run shell"
        case .window: return "Window"
        }
    }

    /// The name of the HUD and Settings list section ("Shortcuts"); the same words everywhere, Help included.
    var groupTitle: String {
        switch self {
        case .app: return "Apps"
        case .keys: return "Shortcuts"
        case .shell: return "Shell"
        case .window: return "Windows"
        }
    }
}
