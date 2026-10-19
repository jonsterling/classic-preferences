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
    let keywords: [String]
    let makeView: () -> AnyView

    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return false }
        return title.lowercased().contains(q) || keywords.contains { $0.lowercased().contains(q) }
    }
}

enum PaneRegistry {
    private static func pane<V: View>(_ id: String, _ title: String, _ icon: PaneIcon, _ row: PaneRow,
                                      settings: String?, keywords: [String] = [],
                                      @ViewBuilder _ view: @escaping () -> V) -> Pane {
        Pane(id: id, title: title, icon: icon, row: row, settingsID: settings, keywords: keywords,
             makeView: { AnyView(view()) })
    }

    static let all: [Pane] = [
        // Personal
        pane("general", "General", .uti("gear"), .personal, settings: "com.apple.Appearance-Settings.extension",
             keywords: ["appearance", "dark mode", "light", "accent", "highlight", "scroll bars", "browser", "tabs", "sidebar"]) { GeneralPane() },
        pane("desktop", "Desktop & Screen Saver", .uti("wallpaper"), .personal, settings: "com.apple.Wallpaper-Settings.extension",
             keywords: ["wallpaper", "background", "screen saver", "picture"]) { DesktopScreenSaverPane() },
        pane("dock", "Dock & Menu Bar", .uti("desktop"), .personal, settings: "com.apple.Desktop-Settings.extension",
             keywords: ["dock", "menu bar", "magnification", "minimize", "hide", "recent"]) { DockPane() },
        pane("missioncontrol", "Mission Control", .app("/System/Applications/Mission Control.app"), .personal, settings: "com.apple.Desktop-Settings.extension",
             keywords: ["spaces", "hot corners", "expose", "stage manager", "windows"]) { MissionControlPane() },
        pane("language", "Language & Region", .uti("language"), .personal, settings: "com.apple.Localization-Settings.extension",
             keywords: ["language", "region", "locale", "calendar", "temperature", "units", "measurement", "week"]) { LanguageRegionPane() },
        pane("security", "Security & Privacy", .uti("privacy"), .personal, settings: "com.apple.settings.PrivacySecurity.extension",
             keywords: ["gatekeeper", "filevault", "firewall", "privacy", "camera", "microphone", "location", "full disk access", "accessibility"]) { SecurityPrivacyPane() },
        pane("spotlight", "Spotlight", .uti("search"), .personal, settings: "com.apple.Spotlight-Settings.extension",
             keywords: ["search", "index", "mdutil"]) { SpotlightPane() },
        pane("notifications", "Notifications", .uti("notifications"), .personal, settings: "com.apple.Notifications-Settings.extension",
             keywords: ["alerts", "banners", "focus", "do not disturb", "badges"]) { NotificationsPane() },

        // Hardware
        pane("displays", "Displays", .uti("display"), .hardware, settings: "com.apple.Displays-Settings.extension",
             keywords: ["resolution", "brightness", "night shift", "monitor", "refresh", "arrangement", "mirror", "color profile"]) { DisplaysPane() },
        pane("energy", "Energy Saver", .uti("energy-saver"), .hardware, settings: "com.apple.Battery-Settings.extension",
             keywords: ["battery", "sleep", "power", "power nap", "low power", "pmset", "schedule"]) { EnergySaverPane() },
        pane("keyboard", "Keyboard", .uti("keyboard"), .hardware, settings: "com.apple.Keyboard-Settings.extension",
             keywords: ["key repeat", "input sources", "shortcuts", "text", "fn", "function keys", "autocorrect", "dictation"]) { KeyboardPane() },
        pane("mouse", "Mouse", .uti("trackpad-and-mouse"), .hardware, settings: "com.apple.Mouse-Settings.extension",
             keywords: ["tracking", "scroll", "natural", "double-click", "pointer"]) { MousePane() },
        pane("trackpad", "Trackpad", .uti("touch"), .hardware, settings: "com.apple.Trackpad-Settings.extension",
             keywords: ["tap to click", "gestures", "force click", "scroll", "three finger drag"]) { TrackpadPane() },
        pane("printers", "Printers & Scanners", .app("/System/Applications/Utilities/Print Center.app"), .hardware, settings: "com.apple.Print-Scan-Settings.extension",
             keywords: ["printer", "scanner", "print", "cups", "paper"]) { PrintersPane() },
        pane("sound", "Sound", .uti("sound"), .hardware, settings: "com.apple.Sound-Settings.extension",
             keywords: ["volume", "output", "input", "microphone", "speakers", "alert", "balance", "mute"]) { SoundPane() },
        pane("startupdisk", "Startup Disk", .uti("internal-drive"), .hardware, settings: "com.apple.Startup-Disk-Settings.extension",
             keywords: ["boot", "volume", "startup"]) { StartupDiskPane() },

        // Internet & Wireless
        pane("icloud", "iCloud", .symbol("icloud.fill", .blue), .internet, settings: "com.apple.systempreferences.AppleIDSettings:icloud",
             keywords: ["apple id", "apple account", "icloud drive", "sync"]) { ICloudPane() },
        pane("internetaccounts", "Internet Accounts", .symbol("at", .blue), .internet, settings: "com.apple.Internet-Accounts-Settings.extension",
             keywords: ["mail", "google", "exchange", "accounts", "caldav"]) { InternetAccountsPane() },
        pane("softwareupdate", "Software Update", .uti("software-update"), .internet, settings: "com.apple.Software-Update-Settings.extension",
             keywords: ["update", "upgrade", "app store", "beta", "automatic updates"]) { SoftwareUpdatePane() },
        pane("network", "Network", .uti("vpn"), .internet, settings: "com.apple.Network-Settings.extension",
             keywords: ["wi-fi", "wifi", "ethernet", "dns", "ip address", "proxy", "vpn", "router"]) { NetworkPane() },
        pane("bluetooth", "Bluetooth", .uti("bluetooth"), .internet, settings: "com.apple.BluetoothSettings",
             keywords: ["devices", "pair", "airpods", "headphones"]) { BluetoothPane() },
        pane("extensions", "Extensions", .symbol("puzzlepiece.extension.fill", .gray), .internet, settings: "com.apple.LoginItems-Settings.extension",
             keywords: ["finder", "share menu", "quick look", "plugins", "login items"]) { ExtensionsPane() },
        pane("sharing", "Sharing", .uti("file-sharing"), .internet, settings: "com.apple.Sharing-Settings.extension",
             keywords: ["computer name", "file sharing", "screen sharing", "remote login", "ssh", "airdrop", "airplay", "handoff"]) { SharingPane() },

        // System
        pane("users", "Users & Groups", .uti("group"), .system, settings: "com.apple.Users-Groups-Settings.extension",
             keywords: ["accounts", "login", "guest", "admin", "password"]) { UsersGroupsPane() },
        pane("screentime", "Screen Time", .uti("screen-time"), .system, settings: "com.apple.Screen-Time-Settings.extension",
             keywords: ["parental controls", "downtime", "app limits", "content"]) { ScreenTimePane() },
        pane("siri", "Siri", .uti("siri"), .system, settings: "com.apple.Siri-Settings.extension",
             keywords: ["apple intelligence", "voice", "assistant", "chatgpt"]) { SiriPane() },
        pane("datetime", "Date & Time", .uti("date-and-time"), .system, settings: "com.apple.Date-Time-Settings.extension",
             keywords: ["clock", "time zone", "24-hour", "ntp", "time server"]) { DateTimePane() },
        pane("timemachine", "Time Machine", .app("/System/Applications/Time Machine.app"), .system, settings: "com.apple.Time-Machine-Settings.extension",
             keywords: ["backup", "restore", "tmutil"]) { TimeMachinePane() },
        pane("accessibility", "Accessibility", .uti("accessibility"), .system, settings: "com.apple.Accessibility-Settings.extension",
             keywords: ["voiceover", "zoom", "reduce motion", "contrast", "transparency", "pointer", "cursor", "invert"]) { AccessibilityPane() },
    ]

    static func pane(id: String) -> Pane? { all.first { $0.id == id } }
    static func panes(in row: PaneRow) -> [Pane] { all.filter { $0.row == row } }
}
