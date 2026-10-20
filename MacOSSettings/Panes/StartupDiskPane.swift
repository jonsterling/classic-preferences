import SwiftUI
import AppKit

private struct StartupVolume: Identifiable, Hashable {
    let url: URL
    let name: String
    let osVersion: String?
    let isStartup: Bool
    var id: URL { url }
}

private enum StartupDisk {
    static var isAppleSilicon: Bool {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname("hw.optional.arm64", &value, &size, nil, 0) == 0 && value == 1
    }

    static func version(at volume: URL) -> String? {
        let plist = volume.appendingPathComponent("System/Library/CoreServices/SystemVersion.plist")
        guard let dict = NSDictionary(contentsOf: plist), let v = dict["ProductUserVisibleVersion"] as? String else { return nil }
        return v
    }

    /// BSD device the volume is mounted from, e.g. "/dev/disk3s1s1".
    static func device(of url: URL) -> String? {
        var st = statfs()
        guard statfs(url.path, &st) == 0 else { return nil }
        return withUnsafePointer(to: &st.f_mntfromname) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) }
        }
    }

    /// The volume macOS is configured to start up from (read-only; needs no password), if it can be determined.
    static func configuredVolume(among volumes: [StartupVolume]) async -> URL? {
        let result = await Shell.runAsync("/usr/sbin/bless", ["--info", "--getBoot"])
        guard result.ok, let boot = result.lines.first?.trimmingCharacters(in: .whitespaces), boot.hasPrefix("/dev/") else { return nil }
        for volume in volumes {
            guard let dev = device(of: volume.url) else { continue }
            // The running system volume is a sealed snapshot ("disk3s1s1") of the boot volume ("disk3s1").
            if dev == boot || dev.hasPrefix(boot + "s") { return volume.url }
        }
        return nil
    }

    static func load() -> [StartupVolume] {
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeIsBrowsableKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
        let root = URL(fileURLWithPath: "/")
        let rootID = (try? root.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier) as? NSObject
        return urls.compactMap { url in
            guard let version = version(at: url) else { return nil }      // only volumes containing macOS
            let name = (try? url.resourceValues(forKeys: [.volumeNameKey]).volumeName) ?? url.lastPathComponent
            let id = (try? url.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier) as? NSObject
            let startup = url.path == "/" || (rootID != nil && id == rootID)
            return StartupVolume(url: url, name: name, osVersion: version, isStartup: startup)
        }
    }
}

struct StartupDiskPane: View {
    @State private var volumes: [StartupVolume] = []
    @State private var selected: URL?
    @State private var changed = false
    @State private var confirmRestart = false

    private let appleSilicon = StartupDisk.isAppleSilicon

    private var selectedVolume: StartupVolume? { volumes.first { $0.url == selected } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Select the system you want to use to start up your computer")
                .font(.system(size: 12))

            ScrollView(.horizontal, showsIndicators: true) {
                HStack(spacing: 10) {
                    ForEach(volumes) { volume in
                        tile(volume)
                    }
                }
                .padding(10)
            }
            .frame(height: 140)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.12)))
            .overlay {
                if volumes.isEmpty {
                    Text("No startup volumes found.").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            .searchTarget("startupdisk.volume-list")

            if let v = selectedVolume {
                Text("You have selected macOS \(v.osVersion ?? "") on the volume “\(v.name)”.")
                    .font(.system(size: 12, weight: .semibold))
                    .searchTarget("startupdisk.selected-system-info")
                if changed {
                    Text("Your computer will start up using \(v.name) after you restart.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }

            if appleSilicon {
                UnsupportedBanner("On Macs with Apple silicon, macOS only lets you change the startup disk from System Settings after you authenticate there, or from Startup Options by holding the power button while the Mac starts up.")
                SystemSettingsLink(title: "Change the startup disk",
                                   paneID: "com.apple.Startup-Disk-Settings.extension")
            } else {
                NoteText("Changing the startup disk asks for an administrator password.")
            }

            HStack {
                Spacer()
                Button("Restart…") { confirmRestart = true }
                    .disabled(appleSilicon || !changed)
                    .searchTarget("startupdisk.restart")
            }
        }
        .onAppear {
            volumes = StartupDisk.load()
            selected = volumes.first(where: \.isStartup)?.url
        }
        .task {
            // Prefer the configured startup disk over the volume that happens to be running now.
            let loaded = StartupDisk.load()
            if let configured = await StartupDisk.configuredVolume(among: loaded), !changed {
                volumes = loaded
                selected = configured
            }
        }
        .alert("Are you sure you want to restart your computer now?", isPresented: $confirmRestart) {
            Button("Restart", role: .destructive) { Shell.appleScript("tell application \"System Events\" to restart") }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your computer will start up using the selected volume.")
        }
    }

    private func tile(_ volume: StartupVolume) -> some View {
        let isSelected = volume.url == selected
        return VStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: volume.url.path))
                .resizable().interpolation(.high)
                .frame(width: 64, height: 64)
            Text(volume.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
            Text("macOS \(volume.osVersion ?? "")").font(.system(size: 10)).foregroundStyle(.secondary)
        }
        .frame(width: 110)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 6).fill(isSelected ? Color.accentColor.opacity(0.25) : .clear))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(isSelected ? Color.accentColor.opacity(0.6) : .clear))
        .contentShape(Rectangle())
        .onTapGesture { choose(volume) }
        .opacity(appleSilicon && !isSelected ? 0.7 : 1)
    }

    private func choose(_ volume: StartupVolume) {
        guard !appleSilicon else { return }          // needs interactive authorization on Apple silicon
        guard volume.url != selected else { return }
        let ok = Shell.runAdminReporting("/usr/sbin/bless --mount \(Shell.quote(volume.url.path)) --setBoot")
        if ok {
            selected = volume.url
            changed = !volume.isStartup
        }
    }
}
