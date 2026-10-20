import SwiftUI
import AppKit

private struct NotifyApp: Identifiable {
    let bundleID: String
    let name: String
    let url: URL
    var id: String { bundleID }
}

struct NotificationsPane: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            UnsupportedBanner("macOS only lets you change notification settings, such as alert styles, badges, sounds and previews, in System Settings.")

            SystemSettingsLink(title: "Notification settings",
                               paneID: "com.apple.Notifications-Settings.extension",
                               detail: "Allow notifications, alert style, badges, sounds, previews and grouping.")
                .searchTarget("notifications.settings")

            PrefBox("Focus / Do Not Disturb") {
                SystemSettingsLink(title: "Focus",
                                   paneID: "com.apple.Focus-Settings.extension",
                                   detail: "Schedules, allowed people and apps, and sharing across devices.")
            }
            .searchTarget("notifications.focus")

            PrefBox("Applications with notification settings") {
                AsyncContent(load: { await Self.loadApps() }) { apps, _ in
                    if apps.isEmpty {
                        Text("No applications found.").foregroundStyle(.secondary)
                    } else {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                ForEach(apps) { app in
                                    HStack(spacing: 8) {
                                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                                            .resizable().frame(width: 20, height: 20)
                                        VStack(alignment: .leading, spacing: 0) {
                                            Text(app.name)
                                            Text(app.bundleID).font(.system(size: 10)).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                    }
                                    .padding(.vertical, 3).padding(.horizontal, 6)
                                    Divider()
                                }
                            }
                        }
                        .frame(height: 150)
                        .border(Color.primary.opacity(0.15))
                    }
                }
            }
            .searchTarget("notifications.application-list")
        }
    }

    /// Apps use their Finder name; helper bundles (e.g. com.apple.Passbook.bundle) use their bundle's name.
    nonisolated private static func displayName(for url: URL, bundleID: String) -> String {
        if url.pathExtension == "app" {
            return FileManager.default.displayName(atPath: url.path)
                .replacingOccurrences(of: ".app", with: "", options: [.anchored, .backwards])
        }
        let info = Bundle(url: url)?.localizedInfoDictionary ?? [:]
        let base = Bundle(url: url)?.infoDictionary ?? [:]
        for key in ["CFBundleDisplayName", "CFBundleName"] {
            if let name = (info[key] ?? base[key]) as? String, !name.isEmpty, !name.contains(".") { return name }
        }
        // Fall back to the last meaningful component of the bundle ID ("com.apple.reminders" → "Reminders").
        let parts = bundleID.split(separator: ".").filter { !["bundle", "notifications", "com", "apple"].contains($0.lowercased()) }
        return parts.last.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? bundleID
    }

    private static func loadApps() async -> [NotifyApp] {
        await Task.detached(priority: .utility) {
            let raw = Prefs.value("apps", domain: "com.apple.ncprefs") as? [[String: Any]] ?? []
            var seen = Set<String>()
            var apps: [NotifyApp] = []
            for entry in raw {
                guard let bundleID = entry["bundle-id"] as? String, seen.insert(bundleID).inserted else { continue }
                var url: URL?
                if let path = entry["path"] as? String, FileManager.default.fileExists(atPath: path) {
                    url = URL(fileURLWithPath: path)
                } else {
                    url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
                }
                guard let url else { continue }
                let name = Self.displayName(for: url, bundleID: bundleID)
                apps.append(NotifyApp(bundleID: bundleID, name: name, url: url))
            }
            return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }.value
    }
}
