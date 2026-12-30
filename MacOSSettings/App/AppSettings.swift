import AppKit
@preconcurrency import var ApplicationServices.kAXTrustedCheckOptionPrompt
import Observation
import ServiceManagement

/// This app's own preferences (Settings… / ⌘,): the global shortcut, taking over the ⌥ + media-key shortcuts that
/// open System Settings, and launching at login. Stored in this app's defaults, never in a system domain.
@Observable
@MainActor
final class AppSettings {
    static let shared = AppSettings()

    private enum Key {
        static let shortcut = "GlobalShortcut"
        static let optionMediaKeys = "TakeOverOptionMediaKeys"
    }

    private(set) var shortcut: KeyShortcut?
    private(set) var takesOverOptionMediaKeys = false
    /// Whether the event tap for ⌥ + media keys is running (false while Accessibility access is missing).
    private(set) var mediaKeysActive = false
    private(set) var launchAtLoginStatus: SMAppService.Status = SMAppService.mainApp.status

    /// With a shortcut active, the app keeps running after its window is closed.
    var keepsRunningInBackground: Bool { shortcut != nil || takesOverOptionMediaKeys }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Key.shortcut) {
            shortcut = try? JSONDecoder().decode(KeyShortcut.self, from: data)
        }
        takesOverOptionMediaKeys = UserDefaults.standard.bool(forKey: Key.optionMediaKeys)
    }

    /// Registers what's configured. Called at launch; never prompts for permissions.
    func activate() {
        applyShortcut()
        if takesOverOptionMediaKeys { startMediaKeys() }
    }

    // MARK: Global shortcut

    /// Returns false (keeping the previous shortcut) when macOS refuses the new combination.
    @discardableResult
    func setShortcut(_ shortcut: KeyShortcut?) -> Bool {
        if let shortcut, !GlobalHotKey.shared.register(shortcut, action: { AppActivation.show() }) {
            applyShortcut()
            return false
        }
        self.shortcut = shortcut
        if let shortcut, let data = try? JSONEncoder().encode(shortcut) {
            UserDefaults.standard.set(data, forKey: Key.shortcut)
        } else {
            UserDefaults.standard.removeObject(forKey: Key.shortcut)
        }
        applyShortcut()
        return true
    }

    /// While recording a new shortcut the old one must not fire.
    func suspendShortcut() { GlobalHotKey.shared.unregister() }
    func resumeShortcut() { applyShortcut() }

    private func applyShortcut() {
        if let shortcut {
            GlobalHotKey.shared.register(shortcut) { AppActivation.show() }
        } else {
            GlobalHotKey.shared.unregister()
        }
    }

    // MARK: ⌥ + media keys

    var hasAccessibilityAccess: Bool { AXIsProcessTrusted() }

    func setTakesOverOptionMediaKeys(_ on: Bool) {
        takesOverOptionMediaKeys = on
        UserDefaults.standard.set(on, forKey: Key.optionMediaKeys)
        if on {
            // Asked for only here, in response to the user turning this on.
            if !AXIsProcessTrusted() {
                AXIsProcessTrustedWithOptions([
                    kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true
                ] as CFDictionary)
            }
            startMediaKeys()
        } else {
            MediaKeyInterceptor.shared.stop()
            mediaKeysActive = false
        }
    }

    /// Keeps the status current: retries starting the tap after Accessibility access was granted, and notices when
    /// the access was revoked or macOS switched the tap off.
    func retryMediaKeys() {
        guard takesOverOptionMediaKeys else { return }
        if mediaKeysActive, !(AXIsProcessTrusted() && MediaKeyInterceptor.shared.isEnabled) {
            MediaKeyInterceptor.shared.stop()
            mediaKeysActive = false
        }
        if !mediaKeysActive { startMediaKeys() }
    }

    private func startMediaKeys() {
        guard AXIsProcessTrusted() else { mediaKeysActive = false; return }
        mediaKeysActive = MediaKeyInterceptor.shared.start { pane, tab in
            AppActivation.show(pane: pane, tab: tab)
        }
    }

    // MARK: Launch at login

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            AppModel.shared.showError("Couldn't change the login item: \(error.localizedDescription)")
        }
        refreshLaunchAtLogin()
    }

    func refreshLaunchAtLogin() {
        launchAtLoginStatus = SMAppService.mainApp.status
    }
}

/// Brings the app and its main window to the front, reopening the window if it was closed.
@MainActor
enum AppActivation {
    /// Set by `MainView` (SwiftUI's `openWindow(id: "main")`).
    static var openMainWindow: (() -> Void)?

    static func show(pane: String? = nil, tab: String? = nil) {
        NSApp.activate()
        if let window = mainWindow {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else {
            openMainWindow?()
        }
        if let pane { AppModel.shared.open(pane, tab: tab) }
    }

    static var mainWindow: NSWindow? {
        NSApp.windows.first { $0.identifier?.rawValue.hasPrefix("main") == true && $0.isVisible }
    }
}
