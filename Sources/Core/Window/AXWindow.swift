import Cocoa

// MARK: - AX window helpers
/// Accessibility helpers shared by the window commands (WindowMover) and focus by direction (WindowFocuser).
enum AXWindow {
    static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    static func frame(of window: AXUIElement) -> CGRect? {
        guard let p = attribute(window, kAXPositionAttribute), let s = attribute(window, kAXSizeAttribute) else {
            return nil
        }
        var point = CGPoint.zero, size = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &point)
        AXValueGetValue(s as! AXValue, .cgSize, &size)
        return CGRect(origin: point, size: size)
    }

    /// An AppKit frame (bottom-left origin) in the top-left coordinates of CGWindowList and AX.
    static func topLeft(_ r: NSRect) -> CGRect {
        let h = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: r.minX, y: h - r.maxY, width: r.width, height: r.height)
    }

    /// A frame for the log: `x,y wxh`, or `?` when there is none.
    static func describe(_ r: CGRect?) -> String {
        guard let r = r else { return "?" }
        return "\(Int(r.minX)),\(Int(r.minY)) \(Int(r.width))x\(Int(r.height))"
    }
}
