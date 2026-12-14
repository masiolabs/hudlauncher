import Cocoa

// MARK: - Centred on the pointer's display
extension NSWindow {
    /// Centres the window on the display the user works on: the one with the mouse pointer. NSWindow.center()
    /// would always pick the screen with the menu bar. Every window of ours opens this way: Settings, Welcome,
    /// About and the HUD.
    func centerOnPointerDisplay() {
        let screens = NSScreen.screens.map { (frame: $0.frame, visible: $0.visibleFrame) }
        guard let frame = WindowDisplay.centered(frame.size, pointer: NSEvent.mouseLocation, screens: screens)
        else { center(); return }
        setFrameOrigin(frame.origin)
    }
}
