import SwiftUI

struct ScreenTimePane: View {
    private let paneID = "com.apple.Screen-Time-Settings.extension"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            UnsupportedBanner("Screen Time on macOS can only be configured in System Settings or through a managed (MDM) configuration profile. There is no supported way to read or change it from another app.")

            VStack(alignment: .leading, spacing: 12) {
                row("downtime", "Downtime", "Schedule time away from the screen.")
                    .searchTarget("screentime.downtime")
                Divider()
                row("app-limits", "App Limits", "Set daily time limits for app categories and websites.")
                    .searchTarget("screentime.app-limits")
                Divider()
                row("communication-limits", "Communication", "Limit who you and your family can communicate with.")
                    .searchTarget("screentime.communication")
                Divider()
                row("content-and-privacy-restrictions", "Content & Privacy",
                    "Block inappropriate content and manage privacy settings.")
                    .searchTarget("screentime.content-privacy")
            }
            .padding(.horizontal, 6)

            NoteText("Each “Open…” button opens the Screen Time pane in System Settings.")
        }
    }

    private func row(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 10) {
            PaneIconView(icon: .uti(icon), size: 24)
            SystemSettingsLink(title: title, paneID: paneID, detail: detail)
        }
    }
}
