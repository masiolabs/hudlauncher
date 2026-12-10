import AppKit
import Testing
@testable import HUDLauncherCore

/// The committed icon renders (PNGs rendered from Resources/icons/*.svg).
@Suite("App icons")
struct AppIconsTests {
    static let resources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Resources")

    static func bitmap(_ name: String) -> NSBitmapImageRep? {
        NSImage(contentsOf: resources.appendingPathComponent(name))?.representations.first as? NSBitmapImageRep
    }

    /// Raw 8-bit samples of a pixel (r, g, b, a), as stored in the PNG - no colour-space conversion.
    static func pixel(_ rep: NSBitmapImageRep, _ x: Int, _ y: Int) -> [Int] {
        var p = [Int](repeating: 0, count: 4)
        rep.getPixel(&p, atX: x, y: y)
        return p
    }

    static func near(_ p: [Int], _ hex: String) -> Bool {
        let v = Int(hex.dropFirst(), radix: 16)!
        let want = [(v >> 16) & 255, (v >> 8) & 255, v & 255]
        return p[3] == 255 && zip(p.prefix(3), want).allSatisfy { abs($0 - $1) <= 2 }
    }

    @Test("tray icon is one 18 pt template image with the 18 px and 36 px renders")
    func trayIcon() throws {
        let icon = try #require(
            AppIcons.tray(resourcePath: { Self.resources.appendingPathComponent("\($0).png").path }))
        #expect(icon.isTemplate)
        #expect(icon.size == NSSize(width: 18, height: 18))
        #expect(icon.representations.map(\.pixelsWide).sorted() == [18, 36])
        #expect(icon.representations.allSatisfy { $0.size == NSSize(width: 18, height: 18) })
    }

    @Test("tray renders are template-ready: black with alpha only, not empty")
    func trayRendersAreBlack() throws {
        for name in ["tray.png", "tray@2x.png"] {
            let rep = try #require(Self.bitmap(name), "\(name)")
            var painted = 0
            for y in 0..<rep.pixelsHigh {
                for x in 0..<rep.pixelsWide {
                    let p = Self.pixel(rep, x, y)
                    guard p[3] > 0 else { continue }
                    painted += 1
                    #expect(p.prefix(3) == [0, 0, 0], "\(name) pixel \(x),\(y)")
                }
            }
            #expect(painted > rep.pixelsWide * rep.pixelsHigh / 10, "\(name) looks empty")
        }
    }

    @Test("app icon: 1024 px rounded square in the Ink palette - ink background, text-coloured frame, key green keys")
    func appIcon() throws {
        let rep = try #require(Self.bitmap("app-icon.png"))
        #expect(rep.pixelsWide == 1024 && rep.pixelsHigh == 1024)
        #expect(Self.pixel(rep, 10, 10)[3] == 0, "outside the rounded square is transparent")
        #expect(Self.near(Self.pixel(rep, 512, 160), "#1c1a2b"), "background (ink)")
        #expect(Self.near(Self.pixel(rep, 265, 520), "#ececf2"), "frame (text colour)")
        #expect(Self.near(Self.pixel(rep, 412, 616), "#9be7b0"), "key (key green)")
    }
}
