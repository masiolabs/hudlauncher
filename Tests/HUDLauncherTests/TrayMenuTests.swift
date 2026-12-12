import Testing
@testable import HUDLauncherCore

/// The order of the menu under the menu-bar icon.
@Suite("Tray menu")
struct TrayMenuTests {
    typealias E = TrayMenu.Entry

    @Test("everyday items first, the service items last, no update item")
    func itemsInOrder() {
        #expect(
            TrayMenu.layout(donationTitle: "Buy us a coffee") == [
                .status, .permission, .statusSeparator,
                .settings, .help, .welcome, .separator,
                .about, .donation("Buy us a coffee"), .separator,
                .openLog, .service, .separator, .quit,
            ])
    }

    @Test("Settings is the first clickable item; Stop Service is never near the top")
    func firstClickIsSafe() {
        let entries = TrayMenu.layout(donationTitle: nil)
        // The status line and the permission item show only when something is wrong.
        let clickable = entries.filter { ![.status, .permission, .statusSeparator, .separator].contains($0) }
        #expect(clickable.first == .settings)
        #expect(clickable.suffix(3) == [.openLog, .service, .quit])
    }

    @Test("without a donation URL the donation item is left out")
    func noDonationWithoutURL() {
        let entries = TrayMenu.layout(donationTitle: nil)
        #expect(!entries.contains { if case .donation = $0 { return true } else { return false } })
        #expect(entries.firstIndex(of: .about).map { entries[$0 + 1] } == .separator)
    }
}
