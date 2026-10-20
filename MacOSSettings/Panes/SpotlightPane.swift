import SwiftUI
import AppKit

private struct IndexVolume: Identifiable {
    let path: String
    let status: String
    var id: String { path }

    var isEnabled: Bool { status.hasPrefix("Indexing enabled") }
    /// Volumes where `mdutil -i` can actually change something.
    var isChangeable: Bool {
        isEnabled || status == "Indexing disabled." || status == "Indexing disabled"
    }
}

struct SpotlightPane: View {
    var body: some View {
        PrefTabView {
            SearchResultsTab().prefTab("Search Results")
            PrivacyTab().prefTab("Privacy")
        }
    }
}

private struct SearchResultsTab: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            UnsupportedBanner("Choose which categories appear in Spotlight results in System Settings.")

            SystemSettingsLink(title: "Search results",
                               paneID: "com.apple.Spotlight-Settings.extension",
                               detail: "Applications, Documents, Folders, Messages, Contacts and other result types.")
                .searchTarget("spotlight.search-result-categories")

            PrefBox("Indexing") {
                AsyncContent(load: { await Self.loadVolumes() }) { volumes, reload in
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(volumes) { volume in
                            VolumeRow(volume: volume, reload: reload)
                            if volume.id != volumes.last?.id { Divider() }
                        }
                        NoteText("Turning indexing on or off and rebuilding the index need an administrator password. Rebuilding can take a long time and uses a lot of CPU.")
                    }
                }
            }
            .searchTarget("spotlight.indexing")
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(height: 400)
    }

    fileprivate static func loadVolumes() async -> [IndexVolume] {
        let result = await Shell.runAsync("/usr/bin/mdutil", ["-s", "-a"])
        var volumes: [IndexVolume] = []
        var path: String?
        for line in result.out.split(separator: "\n", omittingEmptySubsequences: true) {
            if !line.hasPrefix("\t") && !line.hasPrefix(" ") && line.hasSuffix(":") {
                path = String(line.dropLast())
            } else if let current = path {
                volumes.append(IndexVolume(path: current, status: line.trimmingCharacters(in: .whitespaces)))
                path = nil
            }
        }
        return volumes
    }
}

private struct VolumeRow: View {
    let volume: IndexVolume
    let reload: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(volume.path).lineLimit(1).truncationMode(.middle)
                StatusDot(volume.isEnabled, volume.status.isEmpty ? "Unknown" : volume.status)
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            if volume.isChangeable {
                Button(volume.isEnabled ? "Disable Indexing" : "Enable Indexing") {
                    if Shell.runAdminReporting("/usr/bin/mdutil -i \(volume.isEnabled ? "off" : "on") " + Shell.quote(volume.path)) {
                        reload()
                    }
                }
                .controlSize(.small)
                if volume.isEnabled {
                    Button("Rebuild Index…") { rebuild() }
                        .controlSize(.small)
                        .searchTarget("spotlight.rebuild-index", bookmarkable: false)
                }
            } else {
                NoteText("Indexing can't be changed for this volume.")
            }
        }
    }

    private func rebuild() {
        let alert = NSAlert()
        alert.messageText = "Rebuild the Spotlight index for “\(volume.path)”?"
        alert.informativeText = "Spotlight search results will be incomplete until indexing finishes."
        alert.addButton(withTitle: "Rebuild")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if Shell.runAdminReporting("/usr/bin/mdutil -E " + Shell.quote(volume.path)) { reload() }
    }
}

private struct PrivacyTab: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            UnsupportedBanner("Spotlight’s excluded locations live in a protected system file, so they can only be edited in System Settings.")
            SystemSettingsLink(title: "Search Privacy",
                               paneID: "com.apple.Spotlight-Settings.extension",
                               detail: "Prevent Spotlight from searching selected folders and disks.")
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(height: 400)
    }
}
