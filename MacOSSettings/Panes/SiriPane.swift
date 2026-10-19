import SwiftUI

struct SiriPane: View {
    @State private var assistantEnabled: Bool?
    @State private var menuBarVisible: Bool?
    @State private var shortcutEnabled: Bool?
    @State private var explicit: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            UnsupportedBanner("Siri and Apple Intelligence can only be changed in System Settings. macOS keeps their state in protected services, so the values below are read-only and come from preference files that may be out of date.")

            PrefForm {
                PrefRow("Ask Siri:") { status(assistantEnabled) }
                    .searchTarget("siri.ask-siri")
                PrefRow("Keyboard shortcut:") { status(shortcutEnabled) }
                    .searchTarget("siri.keyboard-shortcut")
                PrefRow("Show Siri in menu bar:") { status(menuBarVisible) }
                    .searchTarget("siri.menu-bar")
                PrefRow("Allow explicit content:") { status(explicit) }
                    .searchTarget("siri.explicit-content")
            }

            Divider()

            SystemSettingsLink(title: "Siri & Apple Intelligence",
                               paneID: "com.apple.Siri-Settings.extension",
                               detail: "Turn Siri on or off, language, voice, and Apple Intelligence features.")
                .searchTarget("siri.siri-apple-intelligence")
            SystemSettingsLink(title: "Spotlight",
                               paneID: "com.apple.Spotlight-Settings.extension",
                               detail: "Siri Suggestions and search results.")
                .searchTarget("siri.spotlight")
        }
        .onAppear(perform: load)
    }

    @ViewBuilder
    private func status(_ value: Bool?) -> some View {
        switch value {
        case .some(true): StatusDot(true, "On")
        case .some(false): StatusDot(false, "Off")
        case .none: Text("Unknown").foregroundStyle(.secondary)
        }
    }

    private func load() {
        func flag(_ key: String, _ domain: String) -> Bool? {
            Prefs.value(key, domain: domain) == nil ? nil : Prefs.bool(key, domain: domain)
        }
        assistantEnabled = flag("Assistant Enabled", "com.apple.assistant.support")
        explicit = flag("Allow Explicit Content", "com.apple.assistant.support")
        menuBarVisible = flag("StatusMenuVisible", "com.apple.Siri")
        if let dict = Prefs.value("KeyboardShortcutSAE", domain: "com.apple.Siri") as? [String: Any],
           let enabled = dict["enabled"] as? NSNumber {
            shortcutEnabled = enabled.boolValue
        }
    }
}
