import AppKit
import CoreGraphics

/// Private framework calls, resolved at runtime with dlopen/dlsym so the app keeps working
/// (with the feature hidden) if Apple removes a symbol. All symbols below were verified to be
/// exported on macOS 27 (`dyld_info -exports`), and the getters were called successfully.
enum PrivateAPI {
    static let skyLightPath = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
    static let displayServicesPath = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
    static let coreBrightnessPath = "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
    static let ioBluetoothPath = "/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth"

    static func symbol<T>(_ library: String, _ name: String, as type: T.Type) -> T? {
        guard let handle = dlopen(library, RTLD_LAZY), let pointer = dlsym(handle, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }

    // MARK: SkyLight – appearance

    private typealias GetBool = @convention(c) () -> Bool
    private typealias SetBool = @convention(c) (Bool) -> Void
    private typealias MainConnection = @convention(c) () -> Int32
    private typealias GetFloatForConnection = @convention(c) (Int32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFloatForConnection = @convention(c) (Int32, Float) -> Int32

    static var mainConnectionID: Int32? {
        symbol(skyLightPath, "SLSMainConnectionID", as: MainConnection.self)?()
    }

    static var isDarkMode: Bool? {
        symbol(skyLightPath, "SLSGetAppearanceThemeLegacy", as: GetBool.self)?()
    }

    /// Switches Light/Dark live. Falls back to System Events if the symbol is gone.
    static func setDarkMode(_ dark: Bool) {
        if let set = symbol(skyLightPath, "SLSSetAppearanceThemeLegacy", as: SetBool.self) {
            set(dark)
        } else {
            DispatchQueue.main.async {
                Shell.appleScript("tell application \"System Events\" to tell appearance preferences to set dark mode to \(dark)")
            }
        }
    }

    static var appearanceSwitchesAutomatically: Bool? {
        symbol(skyLightPath, "SLSGetAppearanceThemeSwitchesAutomatically", as: GetBool.self)?()
    }

    static func setAppearanceSwitchesAutomatically(_ auto: Bool) {
        if let set = symbol(skyLightPath, "SLSSetAppearanceThemeSwitchesAutomatically", as: SetBool.self) {
            set(auto)
        } else {
            Prefs.set("AppleInterfaceStyleSwitchesAutomatically", auto, domain: Prefs.global)
            Kick.notify("AppleInterfaceThemeChangedNotification").apply()
        }
    }

    // MARK: SkyLight – menu bar & cursor

    /// "Automatically hide and show the menu bar" (macOS 26+ offers four choices). Stored as two global keys,
    /// the same ones System Settings › Menu Bar writes:
    /// `_HIHideMenuBar` (hide on the desktop) and `AppleMenuBarVisibleInFullscreen` (keep it shown in full screen).
    enum MenuBarHiding: String, CaseIterable {
        case always = "Always", desktopOnly = "On Desktop Only", fullScreenOnly = "In Full Screen Only", never = "Never"

        var hidesOnDesktop: Bool { self == .always || self == .desktopOnly }
        var visibleInFullScreen: Bool { self == .desktopOnly || self == .never }
    }

    static var menuBarHiding: MenuBarHiding {
        let hide = Prefs.bool("_HIHideMenuBar", domain: Prefs.global)
        let visibleInFullScreen = Prefs.bool("AppleMenuBarVisibleInFullscreen", domain: Prefs.global)
        switch (hide, visibleInFullScreen) {
        case (true, false): return .always
        case (true, true): return .desktopOnly
        case (false, false): return .fullScreenOnly
        case (false, true): return .never
        }
    }

    static func setMenuBarHiding(_ value: MenuBarHiding) {
        Prefs.set("_HIHideMenuBar", value.hidesOnDesktop, domain: Prefs.global)
        Prefs.set("AppleMenuBarVisibleInFullscreen", value.visibleInFullScreen, domain: Prefs.global)
        Kick.notify("AppleInterfaceMenuBarHidingChangedNotification").apply()
    }

    static var cursorScale: Float? {
        guard let cid = mainConnectionID,
              let get = symbol(skyLightPath, "SLSGetCursorScale", as: GetFloatForConnection.self) else { return nil }
        var value: Float = 0
        return get(cid, &value) == 0 ? value : nil
    }

    /// Sets the pointer size live (1.0 – 4.0) and persists it in com.apple.universalaccess when allowed.
    @discardableResult
    static func setCursorScale(_ scale: Float) -> Bool {
        guard let cid = mainConnectionID,
              let set = symbol(skyLightPath, "SLSSetCursorScale", as: SetFloatForConnection.self) else { return false }
        let ok = set(cid, scale) == 0
        Prefs.set("mouseDriverCursorSize", Double(scale), domain: "com.apple.universalaccess")
        return ok
    }

    // MARK: DisplayServices – brightness

    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32

    /// Brightness 0…1 for built-in and Apple displays; nil for displays DisplayServices can't drive.
    static func brightness(of display: CGDirectDisplayID) -> Float? {
        guard let get = symbol(displayServicesPath, "DisplayServicesGetBrightness", as: GetBrightness.self) else { return nil }
        var value: Float = 0
        return get(display, &value) == 0 ? value : nil
    }

    @discardableResult
    static func setBrightness(_ value: Float, of display: CGDirectDisplayID) -> Bool {
        guard let set = symbol(displayServicesPath, "DisplayServicesSetBrightness", as: SetBrightness.self) else { return false }
        return set(display, max(0, min(1, value))) == 0
    }

    // MARK: IOBluetooth – controller power
    // Requires NSBluetoothAlwaysUsageDescription in Info.plist (TCC aborts the process otherwise).

    private typealias GetPower = @convention(c) () -> Int32
    private typealias SetPower = @convention(c) (Int32) -> Void

    static var bluetoothPower: Bool? {
        symbol(ioBluetoothPath, "IOBluetoothPreferenceGetControllerPowerState", as: GetPower.self).map { $0() != 0 }
    }

    static func setBluetoothPower(_ on: Bool) {
        symbol(ioBluetoothPath, "IOBluetoothPreferenceSetControllerPowerState", as: SetPower.self)?(on ? 1 : 0)
    }
}

// MARK: - Night Shift (CoreBrightness CBBlueLightClient)

@MainActor
final class NightShift {
    enum Mode: Int32 { case off = 0, sunsetToSunrise = 1, custom = 2 }

    struct Status {
        var active: Bool
        var mode: Mode
        var fromHour: Int32, fromMinute: Int32, toHour: Int32, toMinute: Int32
    }

    static let shared = NightShift()

    private let client: NSObject?

    private init() {
        dlopen(PrivateAPI.coreBrightnessPath, RTLD_LAZY)
        client = (NSClassFromString("CBBlueLightClient") as? NSObject.Type)?.init()
    }

    var isAvailable: Bool { client != nil }

    private func method<T>(_ name: String, as type: T.Type) -> (NSObject, Selector, T)? {
        guard let client else { return nil }
        let sel = NSSelectorFromString(name)
        guard client.responds(to: sel) else { return nil }
        return (client, sel, unsafeBitCast(client.method(for: sel), to: type))
    }

    // Status layout: { BOOL active; BOOL enabled; BOOL sunSchedulePermitted; int mode;
    //                  struct { int h, m } from, to; unsigned long long disableFlags; BOOL available; }
    var status: Status? {
        typealias F = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer) -> Bool
        guard let (obj, sel, f) = method("getBlueLightStatus:", as: F.self) else { return nil }
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: 64, alignment: 8)
        defer { buffer.deallocate() }
        memset(buffer, 0, 64)
        guard f(obj, sel, buffer) else { return nil }
        return Status(active: buffer.load(fromByteOffset: 0, as: UInt8.self) != 0,
                      mode: Mode(rawValue: buffer.load(fromByteOffset: 4, as: Int32.self)) ?? .off,
                      fromHour: buffer.load(fromByteOffset: 8, as: Int32.self),
                      fromMinute: buffer.load(fromByteOffset: 12, as: Int32.self),
                      toHour: buffer.load(fromByteOffset: 16, as: Int32.self),
                      toMinute: buffer.load(fromByteOffset: 20, as: Int32.self))
    }

    func setActive(_ on: Bool) {
        typealias F = @convention(c) (AnyObject, Selector, Bool) -> Bool
        guard let (obj, sel, f) = method("setEnabled:", as: F.self) else { return }
        _ = f(obj, sel, on)
    }

    var strength: Float? {
        typealias F = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<Float>) -> Bool
        guard let (obj, sel, f) = method("getStrength:", as: F.self) else { return nil }
        var value: Float = 0
        return f(obj, sel, &value) ? value : nil
    }

    func setStrength(_ value: Float) {
        typealias F = @convention(c) (AnyObject, Selector, Float, Bool) -> Bool
        guard let (obj, sel, f) = method("setStrength:commit:", as: F.self) else { return }
        _ = f(obj, sel, value, true)
    }

    func setMode(_ mode: Mode) {
        typealias F = @convention(c) (AnyObject, Selector, Int32) -> Bool
        guard let (obj, sel, f) = method("setMode:", as: F.self) else { return }
        _ = f(obj, sel, mode.rawValue)
    }

    func setSchedule(fromHour: Int32, fromMinute: Int32, toHour: Int32, toMinute: Int32) {
        typealias F = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer) -> Bool
        guard let (obj, sel, f) = method("setSchedule:", as: F.self) else { return }
        var schedule: (Int32, Int32, Int32, Int32) = (fromHour, fromMinute, toHour, toMinute)
        withUnsafeMutableBytes(of: &schedule) { _ = f(obj, sel, $0.baseAddress!) }
    }
}
