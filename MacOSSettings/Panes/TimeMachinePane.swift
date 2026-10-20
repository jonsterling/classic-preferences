import SwiftUI
import AppKit

private let timeMachinePlist = "/Library/Preferences/com.apple.TimeMachine.plist"

private struct TMDestination {
    var name = ""
    var kind = ""
    var mountPoint: String?
    var bytesUsed: Int64?
    var bytesAvailable: Int64?
}

private struct TMStatus {
    var running = false
    var percent: Double?
    var phase: String?
}

private struct TMInfo {
    var destination: TMDestination?
    var autoBackup = false
    var status = TMStatus()
    var latestBackup: String?
    var skipPaths: [String] = []
}

private enum TMReader {
    static func plist() -> [String: Any] {
        NSDictionary(contentsOfFile: timeMachinePlist) as? [String: Any] ?? [:]
    }

    static func skipPaths() -> [String] {
        (plist()["SkipPaths"] as? [String] ?? []).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    static func status() async -> TMStatus {
        let out = await Shell.runAsync("/usr/bin/tmutil", ["status"]).out
        var status = TMStatus()
        for line in out.components(separatedBy: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \t;\"")) }
            guard parts.count == 2 else { continue }
            switch parts[0] {
            case "Running": status.running = parts[1] == "1"
            case "Percent": if let p = Double(parts[1]), p >= 0 { status.percent = p }
            case "BackupPhase": status.phase = parts[1]
            default: break
            }
        }
        return status
    }

    static func read() async -> TMInfo {
        var info = TMInfo()
        let prefs = plist()
        info.autoBackup = (prefs["AutoBackup"] as? NSNumber)?.boolValue ?? false
        info.skipPaths = skipPaths()

        let out = await Shell.runAsync("/usr/bin/tmutil", ["destinationinfo"]).out
        if out.contains("Name") {
            var d = TMDestination()
            var id: String?
            for line in out.components(separatedBy: "\n") {
                guard let colon = line.range(of: ":") else { continue }
                let key = line[..<colon.lowerBound].trimmingCharacters(in: .whitespaces)
                let value = line[colon.upperBound...].trimmingCharacters(in: .whitespaces)
                switch key {
                case "Name": if d.name.isEmpty { d.name = value }
                case "Kind": if d.kind.isEmpty { d.kind = value }
                case "Mount Point": if d.mountPoint == nil { d.mountPoint = value }
                case "ID": if id == nil { id = value }
                default: break
                }
            }
            if let dests = prefs["Destinations"] as? [[String: Any]] {
                let match = dests.first { ($0["DestinationID"] as? String) == id } ?? dests.first
                d.bytesUsed = (match?["BytesUsed"] as? NSNumber)?.int64Value
                d.bytesAvailable = (match?["BytesAvailable"] as? NSNumber)?.int64Value
            }
            info.destination = d
        }

        info.status = await status()

        if let mount = info.destination?.mountPoint, !mount.isEmpty {
            // `tmutil latestbackup` tries to mount the disk when it is absent, so only ask when it is already mounted.
            let latest = await Shell.runAsync("/usr/bin/tmutil", ["latestbackup", "-d", mount])
            if latest.ok, !latest.out.isEmpty {
                // Backup folders are named like 2026-05-31-083356(.backup)
                let name = URL(fileURLWithPath: latest.out).lastPathComponent
                    .replacingOccurrences(of: ".backup", with: "").replacingOccurrences(of: ".previous", with: "")
                let f = DateFormatter()
                f.locale = Locale(identifier: "en_US_POSIX")
                f.dateFormat = "yyyy-MM-dd-HHmmss"
                if let date = f.date(from: name) {
                    info.latestBackup = date.formatted(date: .abbreviated, time: .shortened)
                } else {
                    info.latestBackup = name
                }
            } else if latest.ok {
                info.latestBackup = "None"
            } else {
                let message = (latest.out + " " + latest.err).lowercased()
                if message.contains("full disk access") || message.contains("not permitted") || message.contains("permission") {
                    info.latestBackup = "Unavailable (requires Full Disk Access)"
                } else if message.contains("no machine directory") || message.contains("no backups") {
                    info.latestBackup = "None"
                } else {
                    info.latestBackup = "Unavailable"
                }
            }
        } else if info.destination != nil {
            info.latestBackup = "Backup disk not connected"
        }
        return info
    }
}

struct TimeMachinePane: View {
    @State private var info: TMInfo?
    @State private var autoBackup = false
    @State private var showOptions = false
    @State private var busy = false

    var body: some View {
        Group {
            if let info {
                content(info)
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task {
            // Refresh while the pane is visible so backup progress stays current. Read-only.
            while !Task.isCancelled {
                if info == nil {
                    let loaded = await TMReader.read()
                    info = loaded
                    autoBackup = loaded.autoBackup
                } else {
                    info?.status = await TMReader.status()
                }
                try? await Task.sleep(for: .seconds(info?.status.running == true ? 3 : 15))
            }
        }
        .sheet(isPresented: $showOptions) {
            TMOptionsSheet(paths: info?.skipPaths ?? [], done: { showOptions = false },
                           changed: { info?.skipPaths = $0 })
        }
    }

    @ViewBuilder
    private func content(_ info: TMInfo) -> some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(spacing: 14) {
                PaneIconView(icon: .app("/System/Applications/Time Machine.app"), size: 96)
                Text("Time Machine").font(.system(size: 14, weight: .semibold))
                if info.destination != nil {
                    Toggle("Back Up Automatically", isOn: Binding(get: { autoBackup }, set: setAutoBackup))
                        .searchTarget("timemachine.back-up-automatically")
                }
            }
            .frame(width: 190)

            VStack(alignment: .leading, spacing: 12) {
                if let d = info.destination {
                    destinationBox(d, info)
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("No Backup Disk Selected").font(.system(size: 14, weight: .semibold))
                        Text("Time Machine keeps an up-to-date copy of all of the files on your Mac. Select a backup disk to get started.")
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Select Backup Disk…") { openSettings() }
                    }
                }
                Spacer(minLength: 0)
                UnsupportedBanner("Choosing, adding or removing backup disks, and browsing or restoring backups, only works in System Settings (Time Machine needs Full Disk Access for those).")
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func destinationBox(_ d: TMDestination, _ info: TMInfo) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(d.name).font(.system(size: 14, weight: .semibold))
                    .searchTarget("timemachine.backup-disk")
                Text(d.kind.isEmpty ? "Backup disk" : "\(d.kind) backup disk").foregroundStyle(.secondary)
                if let used = d.bytesUsed, let free = d.bytesAvailable {
                    NoteText("\(Self.bytes(free)) available of \(Self.bytes(used + free))")
                        .searchTarget("timemachine.backup-disk-space")
                }
            }
            Divider()
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 6) {
                GridRow {
                    Text("Latest backup:").foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                    Text(info.latestBackup ?? "None")
                        .searchTarget("timemachine.latest-backup")
                }
                GridRow {
                    Text("Next backup:").foregroundStyle(.secondary)
                    Text(nextBackup(info))
                        .searchTarget("timemachine.next-backup")
                }
                GridRow {
                    Text("Status:").foregroundStyle(.secondary)
                    statusView(info.status)
                        .searchTarget("timemachine.backup-status")
                }
            }
            if info.status.running, let p = info.status.percent {
                ProgressView(value: p).frame(maxWidth: 280)
            }
            HStack {
                if info.status.running {
                    Button("Stop Backup") { run("/usr/bin/tmutil stopbackup") }
                        .searchTarget("timemachine.stop-backup")
                } else {
                    Button("Back Up Now") { run("/usr/bin/tmutil startbackup") }
                        .searchTarget("timemachine.back-up-now")
                }
                Button("Select Disk…") { openSettings() }
                    .searchTarget("timemachine.select-backup-disk")
                Button("Options…") { showOptions = true }
                    .searchTarget("timemachine.options")
                    .searchTarget("timemachine.exclude-items", bookmarkable: false)
            }
            .disabled(busy)
            NoteText("Back Up Now, Stop Backup and Back Up Automatically ask for an administrator password.")
        }
    }

    @ViewBuilder
    private func statusView(_ status: TMStatus) -> some View {
        if status.running {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                if let p = status.percent {
                    Text("Backing up… \(Int(p * 100))%")
                } else {
                    Text(status.phase.map { "Backing up… (\($0))" } ?? "Backing up…")
                }
            }
        } else {
            Text("Idle")
        }
    }

    private func nextBackup(_ info: TMInfo) -> String {
        if info.status.running { return "Backing up now" }
        return autoBackup ? "Automatic (hourly, when the backup disk is available)" : "Automatic backups are off"
    }

    private func openSettings() { DeepLink.open("com.apple.Time-Machine-Settings.extension") }

    private func setAutoBackup(_ on: Bool) {
        if Shell.runAdminReporting("/usr/bin/tmutil \(on ? "enable" : "disable")") { autoBackup = on }
    }

    private func run(_ command: String) {
        busy = true
        _ = Shell.runAdminReporting(command)
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            info?.status = await TMReader.status()
            busy = false
        }
    }

    private static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }
}

private struct TMOptionsSheet: View {
    let paths: [String]
    let done: () -> Void
    let changed: ([String]) -> Void

    @State private var list: [String] = []
    @State private var selection: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Exclude these items from backups:").font(.system(size: 13, weight: .semibold))
            List(list, id: \.self, selection: $selection) { path in
                HStack {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: 16, height: 16)
                    Text(URL(fileURLWithPath: path).lastPathComponent)
                    Spacer()
                    Text((path as NSString).deletingLastPathComponent).font(.system(size: 11)).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.head)
                }
                .help(path)
            }
            .listStyle(.bordered)
            .frame(height: 200)
            HStack(spacing: 0) {
                Button { add() } label: { Image(systemName: "plus").frame(width: 20, height: 18) }
                Button { remove() } label: { Image(systemName: "minus").frame(width: 20, height: 18) }
                    .disabled(selection == nil)
                Spacer()
            }
            NoteText(list.isEmpty ? "Nothing is excluded, or the list can't be read." : "Time Machine skips these items. Adding or removing an item asks for an administrator password.")
            HStack {
                Spacer()
                Button("Done", action: done).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480)
        .onAppear { list = paths }
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Exclude"
        guard panel.runModal() == .OK else { return }
        for url in panel.urls where !list.contains(url.path) {
            if Shell.runAdminReporting("/usr/bin/tmutil addexclusion -p \(Shell.quote(url.path))") {
                list.append(url.path)
            }
        }
        list.sort { $0.localizedStandardCompare($1) == .orderedAscending }
        changed(list)
    }

    private func remove() {
        guard let path = selection else { return }
        if Shell.runAdminReporting("/usr/bin/tmutil removeexclusion -p \(Shell.quote(path))") {
            list.removeAll { $0 == path }
            selection = nil
            changed(list)
        }
    }
}
