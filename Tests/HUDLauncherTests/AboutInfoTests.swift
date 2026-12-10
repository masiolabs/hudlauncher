import Foundation
import Testing
@testable import HUDLauncherCore

/// The About window's texts.
@Suite("About info")
struct AboutInfoTests {
    @Test func versionText() {
        #expect(
            AboutInfo.versionText(info: ["CFBundleShortVersionString": "1.7.0", "CFBundleVersion": "1.7.0"])
                == "Version 1.7.0")
        #expect(
            AboutInfo.versionText(info: ["CFBundleShortVersionString": "1.7.0", "CFBundleVersion": "42"])
                == "Version 1.7.0 (42)")
        #expect(AboutInfo.versionText(info: nil) == "Development build")
        let os = OperatingSystemVersion(majorVersion: 15, minorVersion: 2, patchVersion: 1)
        #expect(
            AboutInfo.copyText(info: ["CFBundleShortVersionString": "1.7.0"], os: os)
                == "HUD Launcher 1.7.0, macOS 15.2.1")
    }

    @Test("the donation link is hidden without a URL; its label is never Support and has no ellipsis")
    func donationHiddenWithoutURL() {
        #expect(AppLinks.donationTitle(url: nil, label: "Donate") == nil)
        let url = URL(string: "https://example.com/donate")!
        #expect(AppLinks.donationTitle(url: url, label: "Buy us a coffee") == "Buy us a coffee")
        #expect(AppLinks.donationLabel != "Support" && !AppLinks.donationLabel.hasSuffix("…"))
        if AppLinks.donation == nil { #expect(AppLinks.donationTitle() == nil) }
    }
}
