import SwiftUI

private let softwareUpdateDomain = "/Library/Preferences/com.apple.SoftwareUpdate"
private let commerceDomain = "/Library/Preferences/com.apple.commerce"

/// Reads a boolean from a system-wide preference domain (readable without root). Absent key = nil.
private func readSystemBool(_ key: String, domain: String) -> Bool? {
    let result = Shell.run("/usr/bin/defaults", ["read", domain, key])
    guard result.ok else { return nil }
    return result.out == "1" || result.out.lowercased() == "true"
}

private struct AvailableUpdate: Identifiable {
    let id = UUID()
    let label: String
    var title = ""
    var version = ""
    var size = ""
    var restart = false
}

struct SoftwareUpdatePane: View {
    private enum Phase { case idle, checking, done, failed(String) }

    @State private var phase: Phase = .idle
    @State private var updates: [AvailableUpdate] = []
    @State private var lastChecked: String?
    @State private var autoUpdate = true
    @State private var showAdvanced = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                PaneIconView(icon: .uti("software-update"), size: 64)
                VStack(alignment: .leading, spacing: 5) {
                    Text("macOS \(Self.versionString())").font(.system(size: 15, weight: .semibold))
                        .searchTarget("softwareupdate.current-macos-version")
                    statusView
                    if let lastChecked {
                        NoteText("Last checked: \(lastChecked)")
                            .searchTarget("softwareupdate.last-checked")
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 8) {
                    Button("Check for Updates") { Task { await check() } }
                        .disabled(isChecking)
                        .searchTarget("softwareupdate.check-for-updates")
                    Button("Update Now") { DeepLink.open("com.apple.Software-Update-Settings.extension") }
                        .disabled(updates.isEmpty)
                        .searchTarget("softwareupdate.update-now")
                }
            }

            if !updates.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(updates) { update in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(update.title.isEmpty ? update.label : update.title).font(.system(size: 12, weight: .medium))
                                NoteText([update.version.isEmpty ? nil : "Version \(update.version)",
                                          update.size.isEmpty ? nil : update.size,
                                          update.restart ? "Requires restart" : nil]
                                    .compactMap { $0 }.joined(separator: " • "))
                            }
                            Spacer()
                        }
                        .padding(8)
                        Divider()
                    }
                }
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.04)))
                .searchTarget("softwareupdate.available-updates")
            }

            Spacer(minLength: 0)

            Divider()
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Toggle("Automatically check for updates", isOn: Binding(
                        get: { autoUpdate },
                        set: { setAutomatic($0) }
                    ))
                    .searchTarget("softwareupdate.automatic-updates")
                    Spacer()
                    Button("Advanced…") { showAdvanced = true }
                        .searchTarget("softwareupdate.advanced")
                        .searchTarget("softwareupdate.check-for-updates-automatically", bookmarkable: false)
                        .searchTarget("softwareupdate.download-new-updates", bookmarkable: false)
                        .searchTarget("softwareupdate.install-macos-updates", bookmarkable: false)
                        .searchTarget("softwareupdate.install-app-updates", bookmarkable: false)
                        .searchTarget("softwareupdate.install-security-responses", bookmarkable: false)
                        .searchTarget("softwareupdate.open-in-system-settings", bookmarkable: false)
                }
                NoteText("Your Mac will check for updates in the background. Use Advanced… to choose whether updates are also downloaded and installed automatically. Changes require an administrator password.")
                    .padding(.leading, 20)
            }
            UnsupportedBanner("Installing macOS updates is handled by System Settings, because it needs administrator authorization and restarts your Mac. Use “Update Now” to continue there.")
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear(perform: loadState)
        .sheet(isPresented: $showAdvanced, onDismiss: loadState) {
            AdvancedUpdateSheet(done: { showAdvanced = false })
        }
    }

    private var isChecking: Bool { if case .checking = phase { return true } else { return false } }

    @ViewBuilder private var statusView: some View {
        switch phase {
        case .idle:
            Text("Click “Check for Updates” to look for new software.").foregroundStyle(.secondary)
        case .checking:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Checking for updates…").foregroundStyle(.secondary)
            }
        case .done:
            Text(updates.isEmpty ? "Your Mac is up to date." : "\(updates.count) update\(updates.count == 1 ? " is" : "s are") available.")
        case .failed(let message):
            Text(message).foregroundStyle(.secondary)
        }
    }

    private static func versionString() -> String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let build = Shell.run("/usr/bin/sw_vers", ["-buildVersion"]).out
        let base = "\(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : "")
        return build.isEmpty ? base : "\(base) (\(build))"
    }

    private func loadState() {
        autoUpdate = readSystemBool("AutomaticCheckEnabled", domain: softwareUpdateDomain) ?? true
        let result = Shell.run("/usr/bin/defaults", ["read", softwareUpdateDomain, "LastSuccessfulDate"])
        if result.ok, let date = Self.parse(result.out) { lastChecked = Self.format(date) }
    }

    private static func parse(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return f.date(from: s)
    }

    private static func format(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }

    private func setAutomatic(_ on: Bool) {
        // The master switch is AutomaticCheckEnabled; the download/install options keep their own values.
        let ok = Shell.runAdminReporting("/usr/bin/defaults write \(softwareUpdateDomain) AutomaticCheckEnabled -bool \(on)")
        if ok { autoUpdate = on }
    }

    @MainActor
    private func check() async {
        phase = .checking
        updates = []
        let result = await Shell.runAsync("/usr/sbin/softwareupdate", ["-l"])
        let output = result.out + "\n" + result.err
        let found = Self.parseUpdates(output)
        guard !found.isEmpty || output.contains("No new software available") else {
            phase = .failed("The check could not be completed.")
            return
        }
        updates = found
        phase = .done
        loadState()
    }

    /// Parses `softwareupdate -l` output: "* Label: …" followed by "Title: …, Version: …, Size: …, Recommended: YES, Action: restart,".
    private static func parseUpdates(_ output: String) -> [AvailableUpdate] {
        var result: [AvailableUpdate] = []
        for raw in output.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("* Label:") {
                result.append(AvailableUpdate(label: line.replacingOccurrences(of: "* Label:", with: "").trimmingCharacters(in: .whitespaces)))
            } else if line.hasPrefix("Title:"), !result.isEmpty {
                var update = result.removeLast()
                for part in line.components(separatedBy: ", ") {
                    let pair = part.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                    guard pair.count == 2 else { continue }
                    switch pair[0] {
                    case "Title": update.title = pair[1]
                    case "Version": update.version = pair[1]
                    case "Size": update.size = pair[1]
                    case "Action": update.restart = pair[1].hasPrefix("restart")
                    default: break
                    }
                }
                result.append(update)
            }
        }
        return result
    }
}

// MARK: - Advanced sheet

private struct AdvancedUpdateSheet: View {
    let done: () -> Void

    private struct Option: Identifiable {
        let id: String
        let title: String
        let domain: String
        let keys: [String]
        let defaultValue: Bool
    }

    private static let options: [Option] = [
        .init(id: "check", title: "Check for updates", domain: softwareUpdateDomain, keys: ["AutomaticCheckEnabled"], defaultValue: true),
        .init(id: "download", title: "Download new updates when available", domain: softwareUpdateDomain, keys: ["AutomaticDownload"], defaultValue: true),
        .init(id: "macos", title: "Install macOS updates", domain: softwareUpdateDomain, keys: ["AutomaticallyInstallMacOSUpdates"], defaultValue: false),
        .init(id: "apps", title: "Install app updates from the App Store", domain: commerceDomain, keys: ["AutoUpdate"], defaultValue: false),
        .init(id: "security", title: "Install Security Responses and system files", domain: softwareUpdateDomain,
              keys: ["CriticalUpdateInstall", "ConfigDataInstall"], defaultValue: true),
    ]

    @State private var values: [String: Bool] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Self.options) { option in
                Toggle(option.title, isOn: Binding(
                    get: { values[option.id] ?? option.defaultValue },
                    set: { set(option, $0) }
                ))
                .disabled(option.id != "check" && values["check"] == false)
            }
            NoteText("Each change asks for an administrator password. macOS may only fully honor these settings when changed in System Settings.")
            HStack {
                Button("Open in System Settings…") { DeepLink.open("com.apple.Software-Update-Settings.extension") }
                Spacer()
                Button("Done", action: done).keyboardShortcut(.defaultAction)
            }
            .padding(.top, 6)
        }
        .padding(20)
        .frame(width: 440)
        .onAppear {
            for option in Self.options {
                values[option.id] = option.keys
                    .map { readSystemBool($0, domain: option.domain) ?? option.defaultValue }
                    .allSatisfy { $0 }
            }
        }
    }

    private func set(_ option: Option, _ on: Bool) {
        let commands = option.keys.map { "/usr/bin/defaults write \(option.domain) \($0) -bool \(on)" }
        if Shell.runAdminReporting(commands.joined(separator: " && ")) {
            values[option.id] = on
        }
    }
}
