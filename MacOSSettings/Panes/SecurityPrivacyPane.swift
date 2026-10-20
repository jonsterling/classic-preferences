import SwiftUI
import CoreLocation

struct SecurityPrivacyPane: View {
    private enum Tab: String, CaseIterable { case general = "General", fileVault = "FileVault", firewall = "Firewall", privacy = "Privacy" }
    @State private var tab: Tab = .general

    var body: some View {
        PrefTabView(selection: $tab) {
            SecurityGeneralTab().prefTab("General", tag: Tab.general)
            FileVaultTab().prefTab("FileVault", tag: Tab.fileVault)
            FirewallTab().prefTab("Firewall", tag: Tab.firewall)
            PrivacyTab().prefTab("Privacy", tag: Tab.privacy)
        }
    }
}

private let securityPaneID = "com.apple.preference.security"

// MARK: - General

private struct SecurityGeneralTab: View {
    @State private var gatekeeperOn: Bool?
    @State private var identifiedDevelopers = true
    @State private var lockDelay: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Require password after sleep or screen saver begins")
                    .font(.system(size: 13, weight: .semibold))
                HStack {
                    Text(lockDelay ?? "Unknown").foregroundStyle(.secondary)
                    Spacer()
                    Button("Change in System Settings…") { DeepLink.open("com.apple.Lock-Screen-Settings.extension") }
                        .controlSize(.small)
                }
                NoteText("Current setting as reported by macOS. Newer versions of macOS only allow this to be changed in System Settings.")
            }
            .searchTarget("security.require-password")

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Allow apps downloaded from:").font(.system(size: 13, weight: .semibold))
                RadioRow(selected: gatekeeperOn == true && !identifiedDevelopers, title: "App Store")
                RadioRow(selected: gatekeeperOn == true && identifiedDevelopers, title: "App Store and identified developers")
                if gatekeeperOn == false {
                    RadioRow(selected: true, title: "Anywhere (Gatekeeper is turned off)")
                }
                NoteText("Shows the current Gatekeeper setting. macOS requires you to confirm changes to it in System Settings.")
                HStack {
                    Spacer()
                    Button("Change in System Settings…") { DeepLink.open(securityPaneID) }
                        .controlSize(.small)
                }
            }
            .searchTarget("security.allow-apps-from")
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await load() }
    }

    private func load() async {
        let status = await Shell.runAsync("/usr/sbin/spctl", ["--status", "--verbose"])
        gatekeeperOn = status.out.contains("assessments enabled") ? true : (status.out.contains("assessments disabled") ? false : nil)
        identifiedDevelopers = !status.out.contains("developer id disabled")
        let lock = await Shell.runAsync("/usr/sbin/sysadminctl", ["-screenLock", "status"])
        let text = lock.out + " " + lock.err
        if let range = text.range(of: #"delay is (-?\d+) seconds"#, options: .regularExpression),
           let seconds = text[range].split(separator: " ").dropFirst(2).first.flatMap({ Int($0) }) {
            if seconds <= 0 {
                lockDelay = "Immediately"
            } else {
                let phrase = Self.describe(seconds)
                lockDelay = phrase.prefix(1).uppercased() + phrase.dropFirst()
            }
        } else if text.localizedCaseInsensitiveContains("is off") {
            lockDelay = "Not required"
        } else if text.localizedCaseInsensitiveContains("immediate") {
            lockDelay = "Immediately"
        }
    }

    private static func describe(_ seconds: Int) -> String {
        if seconds < 60 { return "after \(seconds) second\(seconds == 1 ? "" : "s")" }
        let minutes = seconds / 60
        if minutes < 60 { return "after \(minutes) minute\(minutes == 1 ? "" : "s")" }
        let hours = minutes / 60
        return "after \(hours) hour\(hours == 1 ? "" : "s")"
    }
}

/// A display-only radio button (the real setting can only be changed in System Settings).
private struct RadioRow: View {
    let selected: Bool
    let title: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
            Text(title)
        }
    }
}

// MARK: - FileVault

private struct FileVaultTab: View {
    @State private var status: String?
    private var isOn: Bool? {
        guard let status else { return nil }
        if status.contains("FileVault is On") { return true }
        if status.contains("FileVault is Off") { return false }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: isOn == true ? "lock.fill" : "lock.open.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(isOn == true ? Color.accentColor : Color.secondary)
                    .frame(width: 60)
                VStack(alignment: .leading, spacing: 6) {
                    Text(headline).font(.system(size: 13, weight: .semibold))
                    Text("FileVault secures the data on your disk by encrypting its content automatically.")
                        .fixedSize(horizontal: false, vertical: true)
                    NoteText("WARNING: You will need your login password or a recovery key to access your data. If you forget both your password and recovery key, the data will be lost.")
                }
            }
            if let status, status.contains("Encryption in progress") || status.contains("Decryption in progress") {
                NoteText(status)
            }
            HStack {
                StatusDot(isOn == true, status.map { $0.components(separatedBy: "\n").first ?? $0 } ?? "Checking…")
                Spacer()
                Button(isOn == nil ? "Open in System Settings…" : (isOn == true ? "Turn Off FileVault…" : "Turn On FileVault…")) {
                    DeepLink.open(securityPaneID, anchor: "FileVault")
                }
                .searchTarget("security.filevault-toggle")
            }
            NoteText("Turning FileVault on or off requires an administrator's authorization, which macOS only accepts in System Settings.")
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task {
            let result = await Shell.runAsync("/usr/bin/fdesetup", ["status"])
            status = result.out.isEmpty ? "Status unavailable" : result.out
        }
    }

    private var diskName: String { FileManager.default.displayName(atPath: "/") }

    private var headline: String {
        switch isOn {
        case true: return "FileVault is turned on for the disk “\(diskName)”."
        case false: return "FileVault is turned off for the disk “\(diskName)”."
        default: return status == nil ? "Checking FileVault status…" : "The FileVault status could not be read."
        }
    }
}

// MARK: - Firewall

private struct FirewallState {
    var readable = true
    var enabled = false
    var blockAll = false
    var stealth = false
    var allowBuiltIn = true
    var allowDownloaded = true
    var apps: [(path: String, rule: String)] = []
}

private enum FirewallTool {
    static let path = "/usr/libexec/ApplicationFirewall/socketfilterfw"

    static func read() async -> FirewallState {
        var state = FirewallState()
        let global = await Shell.runAsync(path, ["--getglobalstate"]).out
        if global.contains("State = 1") || global.contains("State = 2") || global.localizedCaseInsensitiveContains("is enabled") {
            state.enabled = true
        } else if !(global.contains("State = 0") || global.localizedCaseInsensitiveContains("is disabled")) {
            state.readable = false
        }
        state.blockAll = (await Shell.runAsync(path, ["--getblockall"]).out).localizedCaseInsensitiveContains("enabled")
        state.stealth = (await Shell.runAsync(path, ["--getstealthmode"]).out).localizedCaseInsensitiveContains("mode is on")
        let signed = await Shell.runAsync(path, ["--getallowsigned"]).lines
        for line in signed {
            let enabled = line.contains("ENABLED")
            if line.contains("built-in") { state.allowBuiltIn = enabled }
            if line.contains("downloaded") { state.allowDownloaded = enabled }
        }
        let list = await Shell.runAsync(path, ["--listapps"]).lines
        var current: String?
        for line in list {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let colon = trimmed.range(of: " : "), Int(trimmed[..<colon.lowerBound]) != nil {
                current = trimmed[colon.upperBound...].trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("("), let app = current {
                state.apps.append((app, trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "()"))))
                current = nil
            }
        }
        return state
    }
}

private struct FirewallTab: View {
    @State private var state: FirewallState?
    @State private var showOptions = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: state?.enabled == true ? "flame.fill" : "flame")
                    .font(.system(size: 40))
                    .foregroundStyle(state?.enabled == true ? Color.orange : Color.secondary)
                    .frame(width: 60)
                VStack(alignment: .leading, spacing: 4) {
                    StatusDot(state?.enabled == true, firewallHeadline)
                        .font(.system(size: 13, weight: .semibold))
                    if let state, state.readable {
                        Text(state.enabled
                             ? "The firewall is turned on and set up to prevent unauthorized applications, programs and services from accepting incoming connections."
                             : "The firewall is turned off. All incoming connections are allowed.")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            HStack {
                Button(state?.enabled == true ? "Turn Off Firewall" : "Turn On Firewall") {
                    setState("--setglobalstate", on: !(state?.enabled ?? false))
                }
                .disabled(state?.readable != true)
                .searchTarget("security.firewall-toggle")
                Button("Firewall Options…") { showOptions = true }
                    .disabled(state?.enabled != true)
                    .searchTarget("security.firewall-options")
                    .searchTarget("security.firewall-block-all", bookmarkable: false)
                    .searchTarget("security.firewall-allow-builtin", bookmarkable: false)
                    .searchTarget("security.firewall-allow-signed", bookmarkable: false)
                    .searchTarget("security.firewall-stealth-mode", bookmarkable: false)
            }
            NoteText("Changing firewall settings asks for an administrator password.")
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { state = await FirewallTool.read() }
        .sheet(isPresented: $showOptions) {
            FirewallOptionsSheet(state: $state, set: setState, done: { showOptions = false })
        }
    }

    private var firewallHeadline: String {
        guard let state else { return "Checking…" }
        if !state.readable { return "Firewall status unavailable" }
        return state.enabled ? "Firewall: On" : "Firewall: Off"
    }

    private func setState(_ flag: String, on: Bool) {
        let ok = Shell.runAdminReporting("\(FirewallTool.path) \(flag) \(on ? "on" : "off")")
        if ok { Task { state = await FirewallTool.read() } }
    }
}

private struct FirewallOptionsSheet: View {
    @Binding var state: FirewallState?
    let set: (String, Bool) -> Void
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Firewall Options").font(.headline)
            if let state {
                VStack(alignment: .leading, spacing: 0) {
                    List {
                        ForEach(Array(state.apps.enumerated()), id: \.offset) { _, app in
                            HStack {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().frame(width: 16, height: 16)
                                Text(URL(fileURLWithPath: app.path).lastPathComponent).help(app.path)
                                Spacer()
                                Text(app.rule).font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .listStyle(.bordered)
                    .frame(height: 130)
                    NoteText("Applications and services with their own firewall rule. Adding or removing entries is only possible in System Settings.")
                        .padding(.top, 4)
                }
                Toggle("Block all incoming connections", isOn: Binding(get: { state.blockAll }, set: { set("--setblockall", $0) }))
                NoteText("Blocks all incoming connections except those required for basic Internet services, such as DHCP, Bonjour and IPSec.")
                    .padding(.leading, 20)
                Toggle("Automatically allow built-in software to receive incoming connections",
                       isOn: Binding(get: { state.allowBuiltIn }, set: { set("--setallowsigned", $0) }))
                Toggle("Automatically allow downloaded signed software to receive incoming connections",
                       isOn: Binding(get: { state.allowDownloaded }, set: { set("--setallowsignedapp", $0) }))
                Toggle("Enable stealth mode", isOn: Binding(get: { state.stealth }, set: { set("--setstealthmode", $0) }))
                NoteText("Don't respond to or acknowledge attempts to access this computer from the network by test applications using ICMP, such as Ping.")
                    .padding(.leading, 20)
            }
            HStack {
                Button("Open in System Settings…") { DeepLink.open(securityPaneID, anchor: "Firewall") }
                Spacer()
                Button("OK", action: done).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}

// MARK: - Privacy

private struct PrivacyCategory: Identifiable {
    let id: String
    let title: String
    let icon: PaneIcon
    let anchor: String
    let explanation: String

    static let all: [PrivacyCategory] = [
        .init(id: "location", title: "Location Services", icon: .uti("location"), anchor: "Privacy_LocationServices",
              explanation: "Allow apps to determine your location. Location Services uses Wi-Fi networks and other sources to estimate where you are."),
        .init(id: "contacts", title: "Contacts", icon: .uti("people"), anchor: "Privacy_Contacts",
              explanation: "Allow the applications in the list to access your contacts."),
        .init(id: "calendars", title: "Calendars", icon: .uti("calendar"), anchor: "Privacy_Calendars",
              explanation: "Allow the applications in the list to access your calendars."),
        .init(id: "reminders", title: "Reminders", icon: .symbol("checklist", .orange), anchor: "Privacy_Reminders",
              explanation: "Allow the applications in the list to access your reminders."),
        .init(id: "photos", title: "Photos", icon: .uti("photo-library"), anchor: "Privacy_Photos",
              explanation: "Allow the applications in the list to access your photos."),
        .init(id: "camera", title: "Camera", icon: .uti("camera"), anchor: "Privacy_Camera",
              explanation: "Allow the applications in the list to use your camera."),
        .init(id: "microphone", title: "Microphone", icon: .uti("microphone"), anchor: "Privacy_Microphone",
              explanation: "Allow the applications in the list to use your microphone."),
        .init(id: "screen", title: "Screen Recording", icon: .uti("screen-recording"), anchor: "Privacy_ScreenCapture",
              explanation: "Allow the applications in the list to record the contents of your screen and audio, even while using other applications."),
        .init(id: "accessibility", title: "Accessibility", icon: .uti("accessibility"), anchor: "Privacy_Accessibility",
              explanation: "Allow the applications in the list to control your computer."),
        .init(id: "input", title: "Input Monitoring", icon: .uti("input-monitoring"), anchor: "Privacy_ListenEvent",
              explanation: "Allow the applications in the list to monitor input from your keyboard, mouse and trackpad, even while using other applications."),
        .init(id: "fulldisk", title: "Full Disk Access", icon: .uti("internal-drive"), anchor: "Privacy_AllFiles",
              explanation: "Allow the applications in the list to access data like Mail, Messages, Safari, Home, Time Machine backups and certain administrative settings for all users on this Mac."),
        .init(id: "automation", title: "Automation", icon: .uti("automation"), anchor: "Privacy_Automation",
              explanation: "Allow the applications in the list to control other applications and to access their data."),
        .init(id: "devtools", title: "Developer Tools", icon: .uti("developer-tools"), anchor: "Privacy_DevTools",
              explanation: "Allow the applications in the list to run software locally that does not meet the system's security policy."),
        .init(id: "localnetwork", title: "Local Network", icon: .uti("local-network"), anchor: "Privacy_LocalNetwork",
              explanation: "Allow the applications in the list to find and communicate with devices on your local network."),
        .init(id: "bluetooth", title: "Bluetooth", icon: .uti("bluetooth"), anchor: "Privacy_Bluetooth",
              explanation: "Allow the applications in the list to access Bluetooth."),
    ]
}

private struct PrivacyTab: View {
    @State private var selection = PrivacyCategory.all[0].id
    @State private var locationEnabled: Bool?

    private var current: PrivacyCategory { PrivacyCategory.all.first { $0.id == selection } ?? PrivacyCategory.all[0] }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            List(PrivacyCategory.all, selection: Binding(get: { Optional(selection) }, set: { if let v = $0 { selection = v } })) { category in
                HStack(spacing: 8) {
                    PaneIconView(icon: category.icon, size: 20)
                    Text(category.title).lineLimit(1)
                }
                .tag(category.id)
            }
            .listStyle(.bordered)
            .frame(width: 190, height: 420)
            .prefSection { title in
                guard let category = PrivacyCategory.all.first(where: { $0.title == title }) else { return false }
                selection = category.id
                return true
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    PaneIconView(icon: current.icon, size: 32)
                    Text(current.title).font(.system(size: 15, weight: .semibold))
                }
                Text(current.explanation).fixedSize(horizontal: false, vertical: true)
                if current.id == "location" {
                    StatusDot(locationEnabled == true, locationEnabled.map { $0 ? "Location Services is on" : "Location Services is off" } ?? "Checking…")
                }
                Button("Open in System Settings…") { DeepLink.openPrivacy(current.anchor) }
                Spacer(minLength: 0)
                UnsupportedBanner("macOS only allows privacy permissions to be viewed and granted in System Settings. This app can't read the list of apps that have access, and can't change it.")
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .padding(20)
        .task {
            locationEnabled = await Task.detached { CLLocationManager.locationServicesEnabled() }.value
        }
    }
}
