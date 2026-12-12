import Foundation

// MARK: - Tray menu
/// The items of the menu under the menu-bar icon, top to bottom. Everyday items come first and the service items
/// (Open Log, Stop/Start Service, Quit) last, so the first click into the menu never stops the service. There
/// is no update item: the app never contacts the network.
enum TrayMenu {
    enum Entry: Equatable {
        /// The service status line; shown only when something is wrong.
        case status
        /// Open Permission Settings; shown only when the Accessibility permission is missing.
        case permission
        /// The separator under the status line; hidden with it.
        case statusSeparator
        case settings
        case help
        case welcome
        case about
        /// The donation link with its title; absent when no donation URL is set.
        case donation(String)
        case openLog
        /// Stop Service / Start Service.
        case service
        case quit
        case separator
    }

    /// `donationTitle`: `AppLinks.donationTitle()`; nil leaves the donation item out.
    static func layout(donationTitle: String?) -> [Entry] {
        var entries: [Entry] = [.status, .permission, .statusSeparator, .settings, .help, .welcome, .separator, .about]
        if let donation = donationTitle { entries.append(.donation(donation)) }
        entries += [.separator, .openLog, .service, .separator, .quit]
        return entries
    }
}
