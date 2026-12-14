import Cocoa

// MARK: - HUD controller
/// The HUD window: builds it, fills it with the HUD commands grouped by action type, shows and hides it.
/// It knows nothing about the config file or the event tap; AppController drives it.
final class HUDController {
    private var hudWindow: HUDWindow?
    /// A HUD button was clicked.
    var onAction: ((HUDCommand) -> Void)?
    /// The footer's "esc close" was clicked.
    var onClose: (() -> Void)?
    /// A key reached the HUD window itself because the event tap could not see it.
    var onFallbackKey: ((Hotkey) -> Void)?

    private var items: [HUDCommand] = []

    private var theme = Theme.defaultTheme
    private let panel = HUDPanelView()

    var isVisible: Bool { hudWindow?.isVisible == true }

    /// Shows the HUD in front with these commands and colors, centred on the display with the mouse pointer.
    func show(items: [HUDCommand], theme: Theme) {
        self.items = items
        self.theme = theme
        if hudWindow == nil { createHUD() } else { updateHUD() }
        hudWindow?.centerOnPointerDisplay()
        hudWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Creates the HUD window now, while the app is still an accessory app (call at launch). A window first created
    /// while the app is regular (Settings, Welcome or About open) never reaches another app's full-screen Space and
    /// stays invisible there; one created at launch does (measured on macOS 27).
    func prepare() {
        if hudWindow == nil { createHUD() }
    }

    func hide() {
        hudWindow?.orderOut(nil)
    }

    private func createHUD() {
        Log.debug("Creating the HUD")
        let win = HUDWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 200), styleMask: [.borderless], backing: .buffered,
            defer: false)
        // Keys reach the window only when the event tap couldn't see them (e.g. Secure Keyboard Input).
        win.onKeyDown = { [weak self] event in
            guard let hotkey = Hotkey(keyEvent: event), !event.isARepeat else { return }
            self?.onFallbackKey?(hotkey)
        }
        win.level = .screenSaver; win.backgroundColor = .clear; win.isOpaque = false; win.hasShadow = true
        panel.onAction = { [weak self] item in self?.onAction?(item) }
        panel.onClose = { [weak self] in self?.onClose?() }
        win.contentView?.addSubview(panel)
        self.hudWindow = win
        updateHUD()
    }

    private func updateHUD() {
        Log.debug("Updating the HUD (\(items.count) commands)")
        guard let win = hudWindow else { return }
        let size = panel.render(items: items, theme: theme)
        // The position does not matter here: show() centres the window right after.
        win.setFrame(NSRect(origin: win.frame.origin, size: size), display: true)
        panel.frame = NSRect(origin: .zero, size: size)
        win.invalidateShadow()
    }
}
