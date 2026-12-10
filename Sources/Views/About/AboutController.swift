import Cocoa

// MARK: - About window
/// About HUD Launcher: icon, name, the version (selectable), the product's line, links (Help, then each other one
/// only when it exists), Copy version info for bug reports, and the studio small at the bottom.
final class AboutController: NSViewController {
    static let width: CGFloat = 400
    var onOpenHelp: (() -> Void)?

    private var copyButton: NSButton!

    override func loadView() {
        let w = AboutController.width
        let root = FlippedView(frame: NSRect(x: 0, y: 0, width: w, height: 340))
        view = root
        var y: CGFloat = 24
        func centered(_ field: NSTextField, height: CGFloat, gap: CGFloat = 6) {
            field.alignment = .center
            field.frame = NSRect(x: 20, y: y, width: w - 40, height: height)
            root.addSubview(field)
            y += height + gap
        }

        let icon = NSImageView(frame: NSRect(x: (w - 64) / 2, y: y, width: 64, height: 64))
        icon.image = NSApp.applicationIconImage
        root.addSubview(icon)
        y += 74
        centered(SettingsUI.label("HUD Launcher", size: 20, weight: .bold), height: 26, gap: 2)
        // The version is code-like: monospaced and selectable, for bug reports.
        let version = SettingsUI.label(
            AboutInfo.versionText(info: Bundle.main.infoDictionary).replacingOccurrences(of: "Version ", with: ""),
            size: 11, color: .secondaryLabelColor)
        version.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        version.isSelectable = true
        version.setAccessibilityLabel("Version")
        centered(version, height: 16, gap: 12)
        centered(SettingsUI.label("One key opens the HUD. One more runs what you need."), height: 18, gap: 12)

        // Help first; GitHub, Website and the donation link only once each exists.
        var links: [NSButton] = [AboutController.link("Help") { [weak self] in self?.onOpenHelp?() }]
        for (title, url) in [
            ("GitHub", AppLinks.github), ("Website", AppLinks.website),
            (AppLinks.donationTitle() ?? "", AppLinks.donation),
        ] {
            guard let url = url, !title.isEmpty else { continue }
            links.append(AboutController.link(title) { NSWorkspace.shared.open(url) })
        }
        let total = links.reduce(0) { $0 + $1.frame.width } + CGFloat(links.count - 1) * 16
        var x = (w - total) / 2
        for link in links {
            link.frame.origin = NSPoint(x: x, y: y)
            root.addSubview(link)
            x += link.frame.width + 16
        }
        y += 30
        copyButton = SettingsUI.button("Copy version info", target: self, action: #selector(copyInfo))
        copyButton.controlSize = .small
        copyButton.sizeToFit()
        copyButton.frame.origin = NSPoint(x: (w - copyButton.frame.width) / 2, y: y)
        root.addSubview(copyButton)
        y += copyButton.frame.height + 18
        let rule = NSBox(frame: NSRect(x: 20, y: y, width: w - 40, height: 1))
        rule.boxType = .separator
        root.addSubview(rule)
        y += 12
        // The studio signs small and in one colour, never amber.
        centered(
            SettingsUI.label("Masio Labs · © 2026 · MIT License", size: 11, color: .secondaryLabelColor), height: 16,
            gap: 16)
        root.setFrameSize(NSSize(width: w, height: y))
        preferredContentSize = root.frame.size
    }

    /// A borderless button that looks like a link and runs `action`.
    private static func link(_ title: String, action: @escaping () -> Void) -> NSButton {
        let button = ClosureButton(title: title, action: action)
        button.isBordered = false
        button.attributedTitle = NSAttributedString(
            string: title, attributes: [.foregroundColor: NSColor.linkColor, .font: NSFont.systemFont(ofSize: 13)])
        button.sizeToFit()
        return button
    }

    @objc private func copyInfo() {
        let text = AboutInfo.copyText(
            info: Bundle.main.infoDictionary, os: ProcessInfo.processInfo.operatingSystemVersion)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copyButton.title = "Copied"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.copyButton.title = "Copy version info"
        }
    }
}

/// An NSButton that runs a closure (links in About).
final class ClosureButton: NSButton {
    private var handler: (() -> Void)?

    convenience init(title: String, action: @escaping () -> Void) {
        self.init(frame: .zero)
        self.title = title
        handler = action
        target = self
        self.action = #selector(fire)
    }

    @objc private func fire() { handler?() }
}
