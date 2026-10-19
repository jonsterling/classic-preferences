import Foundation

/// Many `defaults` keys are only picked up after the owning process restarts
/// or after a notification. A `Kick` describes what to do after writing.
enum Kick {
    case dock
    case systemUIServer
    case controlCenter
    case finder
    case windowManager
    /// `activateSettings -u` from SystemAdministration.framework (reloads many HID/user settings).
    case activateSettings
    /// Posts a distributed notification, e.g. `AppleInterfaceThemeChangedNotification`.
    case notify(String)

    static let activateSettingsPath = "/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings"

    func apply() {
        switch self {
        case .dock: Shell.run("/usr/bin/killall", ["Dock"])
        case .systemUIServer: Shell.run("/usr/bin/killall", ["SystemUIServer"])
        case .controlCenter: Shell.run("/usr/bin/killall", ["ControlCenter"])
        case .finder: Shell.run("/usr/bin/killall", ["Finder"])
        case .windowManager: Shell.run("/usr/bin/killall", ["WindowManager"])
        case .activateSettings:
            if FileManager.default.isExecutableFile(atPath: Self.activateSettingsPath) {
                Shell.run(Self.activateSettingsPath, ["-u"])
            }
        case .notify(let name):
            DistributedNotificationCenter.default().postNotificationName(
                Notification.Name(name), object: nil, userInfo: nil, deliverImmediately: true)
        }
    }

    static func apply(_ kicks: [Kick]) {
        guard !kicks.isEmpty else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            kicks.forEach { $0.apply() }
        }
    }
}
