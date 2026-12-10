import Foundation

// MARK: - Theme presets
/// The themes Appearance offers. The preset is derived from the four colours, never stored.
struct ThemePreset {
    let name: String
    let theme: Theme
}

enum ThemePresets {
    static let all: [ThemePreset] = [
        ThemePreset(name: "Ink", theme: Theme.ink),
        ThemePreset(
            name: "Paper", theme: Theme(background: "#f3f3f6", accent: "#6f6d80", keyCap: "#17703c", text: "#1c1a2b")),
        ThemePreset(name: "Mocha", theme: Theme.mocha),
        // Latte's own green (#40a02b) is about 3:1 on its background, too low for small key letters.
        ThemePreset(
            name: "Latte", theme: Theme(background: "#eff1f5", accent: "#8839ef", keyCap: "#2f7a1f", text: "#4c4f69")),
        ThemePreset(
            name: "Cyberpunk",
            theme: Theme(background: "#0d0221", accent: "#ff2a6d", keyCap: "#05d9e8", text: "#d1f7ff")),
        ThemePreset(
            name: "Retro", theme: Theme(background: "#282828", accent: "#fe8019", keyCap: "#b8bb26", text: "#ebdbb2")),
    ]

    /// The preset with exactly these colours (case-insensitive, `#` optional); nil = Custom.
    static func match(_ theme: Theme) -> ThemePreset? {
        let colors = normalized(theme)
        return all.first { normalized($0.theme) == colors }
    }

    private static func normalized(_ theme: Theme) -> [String] {
        [theme.background, theme.accent, theme.keyCap, theme.text].map { color in
            var hex = color.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if hex.hasPrefix("#") { hex.removeFirst() }
            return hex
        }
    }
}

// MARK: - Colour arithmetic
/// Pure colour maths on `#rrggbb` strings: WCAG contrast and whether a background is light.
enum ThemeColor {
    /// Red, green, blue in 0...1; black for text that is not a colour.
    static func rgb(_ hex: String) -> (r: Double, g: Double, b: Double) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return (0, 0, 0) }
        return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
    }

    /// WCAG relative luminance.
    static func luminance(_ hex: String) -> Double {
        func lin(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let c = rgb(hex)
        return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)
    }

    /// WCAG contrast ratio, 1...21.
    static func contrast(_ a: String, _ b: String) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// A light background (Paper, Latte): tints must be stronger to show.
    static func isLight(_ hex: String) -> Bool { luminance(hex) > 0.4 }
}
