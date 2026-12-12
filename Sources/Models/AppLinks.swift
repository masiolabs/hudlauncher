import Foundation

// MARK: - App links
/// The public addresses the app points to. Each is nil until it exists; where
/// a link is nil, its button or menu item is not shown.
enum AppLinks {
    static let github = URL(string: "https://github.com/masiolabs/hudlauncher")
    static let website = URL(string: "https://hudlauncher.masiolabs.com/")
    /// The studio's donation page on Ko-fi (one page for every Masio Labs app).
    static let donation = URL(string: "https://ko-fi.com/masiolabs")
    /// The donation link's words, Ko-fi's own; never "Support", which reads as a support desk.
    static let donationLabel = "Buy us a coffee"

    /// The donation link's title where it is shown (Welcome, tray, About); nil = no link anywhere. No ellipsis: it
    /// opens a web page and asks nothing more.
    static func donationTitle(url: URL? = donation, label: String = donationLabel) -> String? {
        url == nil ? nil : label
    }
}

// MARK: - About info
/// The texts of the About window.
enum AboutInfo {
    /// "Version 1.7.0 (build 1.7.0)" from the bundle's Info.plist values; a build run outside a bundle has none.
    static func versionText(info: [String: Any]?) -> String {
        let short = info?["CFBundleShortVersionString"] as? String
        let build = info?["CFBundleVersion"] as? String
        guard let short = short else { return "Development build" }
        guard let build = build, build != short else { return "Version \(short)" }
        return "Version \(short) (\(build))"
    }

    /// What Copy version info puts on the clipboard, for a bug report.
    static func copyText(info: [String: Any]?, os: OperatingSystemVersion) -> String {
        "HUD Launcher \(versionText(info: info).replacingOccurrences(of: "Version ", with: "")), "
            + "macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
    }
}
