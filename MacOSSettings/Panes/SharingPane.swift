import SwiftUI

// MARK: - Services

private enum SharingKind: String, CaseIterable, Identifiable {
    case screenSharing, fileSharing, mediaSharing, printerSharing, remoteLogin, remoteManagement,
         remoteAppleEvents, bluetoothSharing, internetSharing, contentCaching, airPlayReceiver

    var id: String { rawValue }

    var title: String {
        switch self {
        case .screenSharing: return "Screen Sharing"
        case .fileSharing: return "File Sharing"
        case .mediaSharing: return "Media Sharing"
        case .printerSharing: return "Printer Sharing"
        case .remoteLogin: return "Remote Login"
        case .remoteManagement: return "Remote Management"
        case .remoteAppleEvents: return "Remote Apple Events"
        case .bluetoothSharing: return "Bluetooth Sharing"
        case .internetSharing: return "Internet Sharing"
        case .contentCaching: return "Content Caching"
        case .airPlayReceiver: return "AirPlay Receiver"
        }
    }

    var symbol: String {
        switch self {
        case .screenSharing: return "rectangle.on.rectangle"
        case .fileSharing: return "folder.fill"
        case .mediaSharing: return "music.note"
        case .printerSharing: return "printer.fill"
        case .remoteLogin: return "terminal.fill"
        case .remoteManagement: return "binoculars.fill"
        case .remoteAppleEvents: return "gearshape.2.fill"
        case .bluetoothSharing: return "dot.radiowaves.left.and.right"
        case .internetSharing: return "network"
        case .contentCaching: return "arrow.down.circle.fill"
        case .airPlayReceiver: return "airplayvideo"
        }
    }

    var summary: String {
        switch self {
        case .screenSharing:
            return "Allows users of other computers to remotely view and control the screen of this computer."
        case .fileSharing:
            return "Allows other computers to access shared folders on this computer using SMB."
        case .mediaSharing:
            return "Shares your Music and TV libraries and playlists with other devices on your local network."
        case .printerSharing:
            return "Allows other computers on your network to use the printers connected to this computer."
        case .remoteLogin:
            return "Allows users of other computers to log in to this computer using SSH (Secure Shell), for example from the Terminal."
        case .remoteManagement:
            return "Allows Apple Remote Desktop and other administration tools to observe and control this computer."
        case .remoteAppleEvents:
            return "Allows applications on other computers to send Apple events to applications on this computer."
        case .bluetoothSharing:
            return "Allows Bluetooth devices to send files to this computer and to browse its shared files."
        case .internetSharing:
            return "Shares this computer’s Internet connection with other computers on your network."
        case .contentCaching:
            return "Stores software updates and other Apple content on this computer so other devices on your network can download them faster."
        case .airPlayReceiver:
            return "Lets other Apple devices stream audio and video to this computer using AirPlay."
        }
    }

    /// Root commands that turn the service on / off; nil when we can only link to System Settings.
    var commands: (on: String, off: String)? {
        let launchctl = "/bin/launchctl"
        func daemon(_ label: String, _ plist: String) -> (String, String) {
            ("\(launchctl) enable system/\(label); \(launchctl) bootstrap system /System/Library/LaunchDaemons/\(plist)",
             "\(launchctl) disable system/\(label); \(launchctl) bootout system/\(label)")
        }
        switch self {
        case .remoteLogin: return daemon("com.openssh.sshd", "ssh.plist")
        case .remoteAppleEvents: return daemon("com.apple.AEServer", "com.apple.eppc.plist")
        case .fileSharing: return daemon("com.apple.smbd", "com.apple.smbd.plist")
        case .printerSharing: return ("/usr/sbin/cupsctl --share-printers", "/usr/sbin/cupsctl --no-share-printers")
        case .contentCaching: return ("/usr/bin/AssetCacheManagerUtil activate", "/usr/bin/AssetCacheManagerUtil deactivate")
        default: return nil
        }
    }
}

private struct SharingStates {
    var on: [SharingKind: Bool] = [:]
    var computerName = ""
    var localHostName = ""
    var sharedFolders: [String] = []
}

// MARK: - Loading (read-only)

private enum SharingLoader {
    static func loaded(_ label: String) -> Bool {
        Shell.run("/bin/launchctl", ["print", "system/\(label)"]).ok
    }

    static func load() -> SharingStates {
        var s = SharingStates()
        s.computerName = Shell.run("/usr/sbin/scutil", ["--get", "ComputerName"]).out
        s.localHostName = Shell.run("/usr/sbin/scutil", ["--get", "LocalHostName"]).out

        let ard = Shell.run("/usr/bin/pgrep", ["-x", "ARDAgent"]).ok
        s.on[.remoteManagement] = ard
        s.on[.screenSharing] = !ard && loaded("com.apple.screensharing")
        s.on[.fileSharing] = loaded("com.apple.smbd")
        s.on[.remoteLogin] = loaded("com.openssh.sshd")
        s.on[.remoteAppleEvents] = loaded("com.apple.AEServer")
        s.on[.printerSharing] = Shell.run("/usr/sbin/cupsctl").lines.contains("_share_printers=1")

        let caching = Shell.run("/usr/bin/AssetCacheManagerUtil", ["isActivated"]).out.lowercased()
        s.on[.contentCaching] = caching.contains("activated") && !caching.contains("deactivated")

        s.on[.mediaSharing] = ["home-sharing-enabled", "public-sharing-enabled", "photo-sharing-enabled"].contains {
            Prefs.bool($0, domain: "com.apple.amp.mediasharingd")
        }
        let nat = NSDictionary(contentsOfFile: "/Library/Preferences/SystemConfiguration/com.apple.nat.plist")
        s.on[.internetSharing] = ((nat?["NAT"] as? [String: Any])?["Enabled"] as? NSNumber)?.boolValue ?? false
        // AirPlay Receiver is served by ControlCenter on TCP 7000.
        s.on[.airPlayReceiver] = Shell.run("/usr/sbin/lsof", ["-nP", "-iTCP:7000", "-sTCP:LISTEN"]).lines.count > 1
        // Bluetooth Sharing: state key not verified, leave unknown.

        s.sharedFolders = Shell.run("/usr/sbin/sharing", ["-l"]).lines
            .filter { $0.hasPrefix("name:") }
            .map { $0.dropFirst(5).trimmingCharacters(in: .whitespaces) }
        return s
    }

    /// DNS-label-safe version of a computer name, as macOS derives the Bonjour name.
    static func localHostName(from name: String) -> String {
        let folded = name.folding(options: [.diacriticInsensitive], locale: .current)
        var out = ""
        for ch in folded {
            if ch.isASCII, ch.isLetter || ch.isNumber { out.append(ch) }
            else if ch == "-" || ch == " " || ch == "_" { out.append("-") }
            // everything else (apostrophes, punctuation) is dropped
        }
        while out.contains("--") { out = out.replacingOccurrences(of: "--", with: "-") }
        out = out.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return out.isEmpty ? "Mac" : String(out.prefix(63))
    }
}

// MARK: - Pane

struct SharingPane: View {
    @State private var states: SharingStates?
    @State private var computerName = ""
    @State private var selection: SharingKind? = .fileSharing
    @State private var reloadToken = 0
    @State private var airDrop: String?
    @State private var airDropLoaded = false

    private static let airDropOptions: [(String, String)] = [
        ("Off", "No One"), ("Contacts Only", "Contacts Only"), ("Everyone", "Everyone"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Divider()
            HStack(alignment: .top, spacing: 14) {
                list.frame(width: 230)
                detail.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(height: 320)
        }
        .task(id: reloadToken) {
            let loaded = await Task.detached(priority: .userInitiated) { SharingLoader.load() }.value
            states = loaded
            if computerName.isEmpty { computerName = loaded.computerName }
        }
        .onAppear {
            guard !airDropLoaded else { return }
            airDrop = (Prefs.value("DiscoverableMode", domain: "com.apple.sharingd") as? String) ?? "Contacts Only"
            airDropLoaded = true
        }
    }

    // MARK: Header

    private var proposedHostName: String { SharingLoader.localHostName(from: computerName) }
    private var nameChanged: Bool {
        guard let states else { return false }
        return !computerName.trimmingCharacters(in: .whitespaces).isEmpty && computerName != states.computerName
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Computer Name:")
                TextField("", text: $computerName)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 300)
                    .onSubmit { if nameChanged { applyName() } }
                Button("Apply", action: applyName).disabled(!nameChanged)
                Spacer()
            }
            .searchTarget("sharing.computer-name")
            NoteText("Computers on your local network can access your computer at: \(nameChanged ? proposedHostName : (states?.localHostName ?? proposedHostName)).local")
                .padding(.leading, 96)
                .searchTarget("sharing.local-hostname")

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("AirDrop:").frame(width: 88, alignment: .trailing)
                if airDropLoaded {
                    Picker("AirDrop:", selection: Binding(get: { airDrop }, set: setAirDrop)) {
                        if let airDrop, !Self.airDropOptions.contains(where: { $0.0 == airDrop }) {
                            Text(airDrop).tag(Optional(airDrop))
                        }
                        ForEach(Self.airDropOptions, id: \.0) { Text("Allow me to be discovered by: \($0.1)").tag(Optional($0.0)) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                Spacer()
            }
            .searchTarget("sharing.airdrop")
        }
    }

    // MARK: List

    private var list: some View {
        List(selection: $selection) {
            ForEach(SharingKind.allCases) { kind in
                HStack(spacing: 8) {
                    if let states, states.on[kind] == nil {
                        // State can't be read, so don't show a checkbox that claims "off".
                        Text("–").foregroundStyle(.secondary).frame(width: 16)
                            .help("Change this in System Settings")
                    } else {
                        Toggle("", isOn: toggleBinding(kind))
                            .labelsHidden()
                            .disabled(kind.commands == nil || states == nil)
                            .help(kind.commands == nil ? "Change this in System Settings" : "")
                    }
                    Image(systemName: kind.symbol).frame(width: 18).foregroundStyle(.secondary)
                    Text(kind.title).lineLimit(1)
                }
                .tag(kind)
            }
        }
        .listStyle(.bordered)
        .prefSection { title in
            guard let kind = SharingKind.allCases.first(where: { $0.title == title }) else { return false }
            selection = kind
            return true
        }
    }

    private func toggleBinding(_ kind: SharingKind) -> Binding<Bool> {
        Binding(get: { states?.on[kind] ?? false }, set: { set(kind, $0) })
    }

    // MARK: Detail

    @ViewBuilder
    private var detail: some View {
        if let kind = selection {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: kind.symbol).font(.system(size: 22)).foregroundStyle(.secondary)
                    Text(kind.title).font(.system(size: 15, weight: .semibold))
                }
                if let state = states?.on[kind] {
                    StatusDot(state, state ? "\(kind.title): On" : "\(kind.title): Off")
                } else if states != nil {
                    Text("Status can’t be determined from here.").foregroundStyle(.secondary)
                } else {
                    ProgressView().controlSize(.small)
                }
                Text(kind.summary).fixedSize(horizontal: false, vertical: true)
                extra(for: kind)
                Spacer(minLength: 0)
                if kind.commands == nil {
                    SystemSettingsLink(title: "\(kind.title) can only be changed in System Settings.",
                                       paneID: "com.apple.Sharing-Settings.extension",
                                       detail: linkDetail(kind))
                } else {
                    NoteText("Changing this setting asks for an administrator password.")
                }
            }
            .padding(.top, 4)
        } else {
            Text("Select a service to see its status.").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func extra(for kind: SharingKind) -> some View {
        switch kind {
        case .fileSharing:
            if let folders = states?.sharedFolders, !folders.isEmpty {
                PrefBox("Shared Folders") {
                    ForEach(folders, id: \.self) { Label($0, systemImage: "folder").lineLimit(1) }
                }
                NoteText("Add or remove shared folders and set user access in System Settings under General > Sharing.")
            }
        case .remoteLogin:
            if states?.on[.remoteLogin] == true, let host = states?.localHostName, !host.isEmpty {
                NoteText("To log in to this computer remotely, type: ssh \(NSUserName())@\(host).local")
            }
        default:
            EmptyView()
        }
    }

    private func linkDetail(_ kind: SharingKind) -> String? {
        switch kind {
        case .screenSharing: return "macOS only allows enabling Screen Sharing in System Settings."
        case .remoteManagement: return "Privileges and users are configured in System Settings."
        case .airPlayReceiver: return "The AirPlay Receiver setting is not exposed to other apps."
        case .mediaSharing: return "Requires your Apple Account."
        default: return nil
        }
    }

    // MARK: Actions

    private func set(_ kind: SharingKind, _ on: Bool) {
        guard let commands = kind.commands else { return }
        selection = kind
        _ = Shell.runAdminReporting(on ? commands.on : commands.off)
        reloadToken += 1
    }

    private func applyName() {
        let name = computerName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let host = SharingLoader.localHostName(from: name)
        let command = "/usr/sbin/scutil --set ComputerName \(Shell.quote(name)); /usr/sbin/scutil --set LocalHostName \(Shell.quote(host))"
        if Shell.runAdminReporting(command) {
            computerName = name
        }
        reloadToken += 1
    }

    private func setAirDrop(_ value: String?) {
        guard let value else { return }
        airDrop = value
        Prefs.set("DiscoverableMode", value, domain: "com.apple.sharingd")
        DispatchQueue.global(qos: .userInitiated).async {
            Shell.run("/usr/bin/killall", ["sharingd"])
        }
    }
}
