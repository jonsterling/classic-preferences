import SwiftUI

struct MissionControlPane: View {
    @State private var showHotCorners = false
    @State private var cornersVersion = 0

    var body: some View {
        PrefForm {
            Section {
                DefaultsToggle(title: "Automatically rearrange Spaces based on most recent use",
                               domain: "com.apple.dock", key: "mru-spaces", defaultValue: true, kicks: [.dock])
                    .searchTarget("missioncontrol.rearrange-spaces")
                DefaultsToggle(title: "When switching to an application, switch to a Space with open windows for it",
                               domain: Prefs.global, key: "AppleSpacesSwitchOnActivate", defaultValue: true, kicks: [.dock])
                    .searchTarget("missioncontrol.switch-space-on-activate")
                DefaultsToggle(title: "Group windows by application",
                               domain: "com.apple.dock", key: "expose-group-apps", kicks: [.dock])
                    .searchTarget("missioncontrol.group-windows")
                DefaultsToggle(title: "Displays have separate Spaces",
                               domain: "com.apple.spaces", key: "spans-displays", inverted: true)
                    .searchTarget("missioncontrol.separate-spaces")
                NoteText("Changing “Displays have separate Spaces” takes effect after you log out and back in.")
            }

            Divider()

            Section {
                DefaultsToggle(title: "Stage Manager", domain: "com.apple.WindowManager", key: "GloballyEnabled")
                    .searchTarget("missioncontrol.stage-manager")
                NoteText("Keeps the current window in the center and arranges your other windows at the side.")
            }

            Divider()

            PrefRow("Hot Corners:") {
                HStack {
                    HotCornersSummary(version: cornersVersion)
                    Spacer()
                    Button("Hot Corners…") { showHotCorners = true }
                }
            }
            .searchTarget("missioncontrol.hot-corners")

            SystemSettingsLink(title: "Click wallpaper to reveal desktop",
                               paneID: "com.apple.Desktop-Settings.extension",
                               detail: "This option is only available in System Settings.")
                .searchTarget("missioncontrol.click-wallpaper-reveal-desktop")
        }
        .sheet(isPresented: $showHotCorners, onDismiss: { cornersVersion += 1 }) { HotCornersSheet() }
    }
}

// MARK: - Hot corners

private enum Corner: CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight

    var key: String {
        switch self {
        case .topLeft: return "wvous-tl-corner"
        case .topRight: return "wvous-tr-corner"
        case .bottomLeft: return "wvous-bl-corner"
        case .bottomRight: return "wvous-br-corner"
        }
    }
    var modifierKey: String { key.replacingOccurrences(of: "-corner", with: "-modifier") }
}

private let hotCornerActions: [(Int, String)] = [
    (1, "–"), (2, "Mission Control"), (3, "Application Windows"), (4, "Desktop"),
    (5, "Start Screen Saver"), (6, "Disable Screen Saver"), (10, "Put Display to Sleep"),
    (11, "Launchpad"), (12, "Notification Center"), (13, "Lock Screen"), (14, "Quick Note"),
]

private func hotCornerValue(_ corner: Corner) -> Int {
    max(1, Prefs.get(corner.key, domain: "com.apple.dock", default: 1))
}

private struct HotCornersSummary: View {
    /// Changes after the sheet closes so the summary is re-read.
    let version: Int

    var body: some View {
        let active = Corner.allCases.filter { hotCornerValue($0) > 1 }.count
        Text(active == 0 ? "None active" : "\(active) of 4 corners active")
            .foregroundStyle(.secondary)
    }
}

private struct HotCornersSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var values: [String: Int] = [:]

    var body: some View {
        VStack(spacing: 16) {
            Text("Select a screen corner action:")
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 0) {
                HStack(alignment: .top) {
                    picker(.topLeft)
                    Spacer()
                    picker(.topRight)
                }
                Spacer()
                HStack(alignment: .bottom) {
                    picker(.bottomLeft)
                    Spacer()
                    picker(.bottomRight)
                }
            }
            .padding(10)
            .frame(width: 480, height: 190)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.3), lineWidth: 2))

            HStack {
                NoteText("The Dock restarts when you change a corner.")
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
        .onAppear {
            for corner in Corner.allCases { values[corner.key] = hotCornerValue(corner) }
        }
    }

    private func picker(_ corner: Corner) -> some View {
        Picker("", selection: Binding(
            get: { values[corner.key] ?? 1 },
            set: { new in
                values[corner.key] = new
                Prefs.set(corner.key, new, domain: "com.apple.dock")
                Prefs.set(corner.modifierKey, 0, domain: "com.apple.dock")
                Kick.apply([.dock])
            }
        )) {
            ForEach(hotCornerActions, id: \.0) { Text($0.1).tag($0.0) }
        }
        .labelsHidden()
        .fixedSize()
    }
}
