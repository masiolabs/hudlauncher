import AppKit

// MARK: - App icons
/// The app's icons. Sources are Resources/icons/*.svg; the PNGs rendered from them are committed.
enum AppIcons {
    /// Point size of the tray icon in the menu bar.
    static let traySize = NSSize(width: 18, height: 18)

    /// The tray icon: the 18 px and 36 px renders (tray.png, tray@2x.png) as one 18 pt template image, so the
    /// system picks the sharp one per screen and tints it for a light or dark bar. `resourcePath` maps a PNG's
    /// name (without extension) to its file. Nil when neither render can be read.
    static func tray(resourcePath: (String) -> String) -> NSImage? {
        let icon = NSImage(size: traySize)
        for name in ["tray", "tray@2x"] {
            guard let rep = NSImage(contentsOfFile: resourcePath(name))?.representations.first else { continue }
            rep.size = traySize
            icon.addRepresentation(rep)
        }
        guard !icon.representations.isEmpty else { return nil }
        icon.isTemplate = true
        return icon
    }

    /// The product's small mark (the tray icon as a template image) for the HUD footer and our windows; the
    /// bundle's copy, or the repo's Resources/ when run unbundled. Nil when it cannot be read.
    static func mark() -> NSImage? {
        if let cached = markCache { return cached }
        markCache = tray { name in Bundle.main.path(forResource: name, ofType: "png") ?? "Resources/\(name).png" }
        return markCache
    }
    private static var markCache: NSImage?
}
