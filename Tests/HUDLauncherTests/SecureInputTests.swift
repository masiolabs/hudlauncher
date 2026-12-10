import Testing
@testable import HUDLauncherCore

/// Who is named as holding Secure Keyboard Input (SecureInput.describe), from plain values. No session is read.
@Suite("Secure Input holder")
struct SecureInputTests {
    typealias H = SecureInput.Holder
    static let managers = ["1Password"]

    @Test("a locked screen is named, never a running password manager")
    func lockScreen() {
        #expect(SecureInput.describe(screenLocked: true, holder: nil, managers: Self.managers) == "the lock screen")
        let loginwindow = H(bundle: "com.apple.loginwindow", name: "loginwindow", isActive: true)
        #expect(
            SecureInput.describe(screenLocked: false, holder: loginwindow, managers: Self.managers) == "the lock screen"
        )
    }

    @Test("a known holder is trusted, also in front")
    func knownHolder() {
        let terminal = H(bundle: "com.apple.Terminal", name: "Terminal", isActive: true)
        #expect(SecureInput.describe(screenLocked: false, holder: terminal, managers: Self.managers) == "Terminal")
    }

    @Test("an unknown app in front is the reported owner by default: running password managers are guessed instead")
    func unknownFrontApp() {
        let safari = H(bundle: "com.apple.Safari", name: "Safari", isActive: true)
        #expect(SecureInput.describe(screenLocked: false, holder: safari, managers: Self.managers) == "1Password")
        #expect(SecureInput.describe(screenLocked: false, holder: safari, managers: []) == "Safari")
        let background = H(bundle: "com.example.x", name: "X", isActive: false)
        #expect(SecureInput.describe(screenLocked: false, holder: background, managers: Self.managers) == "X")
    }

    @Test("no reported holder: the running password managers, or nobody")
    func noHolder() {
        #expect(
            SecureInput.describe(screenLocked: false, holder: nil, managers: ["1Password", "Bitwarden"])
                == "1Password, Bitwarden")
        #expect(SecureInput.describe(screenLocked: false, holder: nil, managers: []) == nil)
    }
}
