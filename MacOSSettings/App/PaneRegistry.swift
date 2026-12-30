import SwiftUI

enum PaneRow: Int, CaseIterable {
    case personal, hardware, internet, system
}

struct Pane: Identifiable {
    let id: String
    let title: String
    let icon: PaneIcon
    let row: PaneRow
    /// `x-apple.systempreferences:` pane ID for the "Open in System Settings…" fallback.
    let settingsID: String?
    let makeView: () -> AnyView
}

@MainActor
enum PaneRegistry {
    private static func pane<V: View>(_ id: String, _ title: String, _ icon: PaneIcon, _ row: PaneRow,
                                      settings: String?,
                                      @ViewBuilder _ view: @escaping () -> V) -> Pane {
        Pane(id: id, title: title, icon: icon, row: row, settingsID: settings,
             makeView: { AnyView(view()) })
    }

    static let all: [Pane] = [
        // Personal
        pane("general", "General", .app("/System/Library/ExtensionKit/Extensions/Appearance.appex"), .personal, settings: "com.apple.Appearance-Settings.extension") { GeneralPane() },
        pane("desktop", "Desktop & Screen Saver", .uti("wallpaper"), .personal, settings: "com.apple.Wallpaper-Settings.extension") { DesktopScreenSaverPane() },
        pane("dock", "Dock & Menu Bar", .uti("desktop"), .personal, settings: "com.apple.Desktop-Settings.extension") { DockPane() },
        pane("missioncontrol", "Mission Control", .app("/System/Applications/Mission Control.app"), .personal, settings: "com.apple.Desktop-Settings.extension") { MissionControlPane() },
        pane("language", "Language & Region", .uti("language"), .personal, settings: "com.apple.Localization-Settings.extension") { LanguageRegionPane() },
        pane("security", "Security & Privacy", .uti("privacy"), .personal, settings: "com.apple.settings.PrivacySecurity.extension") { SecurityPrivacyPane() },
        pane("spotlight", "Spotlight", .uti("search"), .personal, settings: "com.apple.Spotlight-Settings.extension") { SpotlightPane() },
        pane("notifications", "Notifications", .uti("notifications"), .personal, settings: "com.apple.Notifications-Settings.extension") { NotificationsPane() },

        // Hardware
        pane("displays", "Displays", .uti("display"), .hardware, settings: "com.apple.Displays-Settings.extension") { DisplaysPane() },
        pane("energy", "Energy Saver", .uti("energy-saver"), .hardware, settings: "com.apple.Battery-Settings.extension") { EnergySaverPane() },
        pane("keyboard", "Keyboard", .uti("keyboard"), .hardware, settings: "com.apple.Keyboard-Settings.extension") { KeyboardPane() },
        pane("mouse", "Mouse", .uti("trackpad-and-mouse"), .hardware, settings: "com.apple.Mouse-Settings.extension") { MousePane() },
        pane("trackpad", "Trackpad", .uti("touch"), .hardware, settings: "com.apple.Trackpad-Settings.extension") { TrackpadPane() },
        pane("printers", "Printers & Scanners", .app("/System/Applications/Utilities/Print Center.app"), .hardware, settings: "com.apple.Print-Scan-Settings.extension") { PrintersPane() },
        pane("sound", "Sound", .uti("sound"), .hardware, settings: "com.apple.Sound-Settings.extension") { SoundPane() },
        pane("startupdisk", "Startup Disk", .uti("internal-drive"), .hardware, settings: "com.apple.Startup-Disk-Settings.extension") { StartupDiskPane() },

        // Internet & Wireless
        pane("icloud", "iCloud", .symbol("icloud.fill", .blue), .internet, settings: "com.apple.systempreferences.AppleIDSettings:icloud") { ICloudPane() },
        pane("internetaccounts", "Internet Accounts", .symbol("at", .blue), .internet, settings: "com.apple.Internet-Accounts-Settings.extension") { InternetAccountsPane() },
        pane("softwareupdate", "Software Update", .uti("software-update"), .internet, settings: "com.apple.Software-Update-Settings.extension") { SoftwareUpdatePane() },
        pane("network", "Network", .uti("vpn"), .internet, settings: "com.apple.Network-Settings.extension") { NetworkPane() },
        pane("bluetooth", "Bluetooth", .uti("bluetooth"), .internet, settings: "com.apple.BluetoothSettings") { BluetoothPane() },
        pane("extensions", "Extensions", .symbol("puzzlepiece.extension.fill", .gray), .internet, settings: "com.apple.LoginItems-Settings.extension") { ExtensionsPane() },
        pane("sharing", "Sharing", .uti("file-sharing"), .internet, settings: "com.apple.Sharing-Settings.extension") { SharingPane() },

        // System
        pane("users", "Users & Groups", .uti("group"), .system, settings: "com.apple.Users-Groups-Settings.extension") { UsersGroupsPane() },
        pane("screentime", "Screen Time", .uti("screen-time"), .system, settings: "com.apple.Screen-Time-Settings.extension") { ScreenTimePane() },
        pane("siri", "Siri", .uti("siri"), .system, settings: "com.apple.Siri-Settings.extension") { SiriPane() },
        pane("datetime", "Date & Time", .uti("date-and-time"), .system, settings: "com.apple.Date-Time-Settings.extension") { DateTimePane() },
        pane("timemachine", "Time Machine", .app("/System/Applications/Time Machine.app"), .system, settings: "com.apple.Time-Machine-Settings.extension") { TimeMachinePane() },
        pane("accessibility", "Accessibility", .uti("accessibility"), .system, settings: "com.apple.Accessibility-Settings.extension") { AccessibilityPane() },
    ]

    static func pane(id: String) -> Pane? { all.first { $0.id == id } }
    static func panes(in row: PaneRow) -> [Pane] { all.filter { $0.row == row } }
}
