import SwiftUI
import SystemConfiguration
import CoreWLAN
import CoreLocation

// MARK: - Model

private enum LinkState {
    case connected, selfAssigned, disconnected, inactive

    var color: Color {
        switch self {
        case .connected: return .green
        case .selfAssigned: return .yellow
        case .disconnected: return .red
        case .inactive: return Color.secondary.opacity(0.5)
        }
    }
}

private struct NetService: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let device: String
    let port: String
    let disabled: Bool
    var state: LinkState = .inactive
    var address: String?

    static func == (a: NetService, b: NetService) -> Bool { a.name == b.name }
    func hash(into hasher: inout Hasher) { hasher.combine(name) }

    var isWiFi: Bool { port == "Wi-Fi" || port == "AirPort" }
}

private struct NetOverview {
    var locations: [String] = []
    var currentLocation = ""
    var services: [NetService] = []
}

private struct NetDetail {
    enum Mode { case dhcp, manual, bootp, off, unknown }
    var mode: Mode = .unknown
    var ip = "", mask = "", router = ""
    /// Manually configured DNS servers (what the Advanced sheet edits).
    var manualDNS: [String] = []
    /// What is actually in use (manual servers, or those handed out by DHCP).
    var effectiveDNS: [String] = []
    var searchDomains: [String] = []
    var wifiPowered: Bool?
    var ssid: String?

    var modeText: String {
        switch mode {
        case .dhcp: return "Using DHCP"
        case .manual: return "Manually"
        case .bootp: return "Using BOOTP"
        case .off: return "Off"
        case .unknown: return "—"
        }
    }
}

// MARK: - Loading (read-only)

private enum NetLoader {
    static let tool = "/usr/sbin/networksetup"

    static func overview() -> NetOverview {
        var result = NetOverview()
        result.locations = Shell.run(tool, ["-listlocations"]).lines
        result.currentLocation = Shell.run(tool, ["-getcurrentlocation"]).out

        let lines = Shell.run(tool, ["-listnetworkserviceorder"]).lines
        var index = 0
        while index < lines.count {
            let line = lines[index]
            index += 1
            guard line.hasPrefix("("), !line.hasPrefix("(Hardware"),
                  let close = line.firstIndex(of: ")") else { continue }
            let marker = line[line.index(after: line.startIndex)..<close]
            let name = String(line[line.index(after: close)...]).trimmingCharacters(in: .whitespaces)
            var port = "", device = ""
            if index < lines.count, lines[index].hasPrefix("(Hardware Port:") {
                var info = lines[index]
                info.removeFirst(); info.removeLast()
                if let r = info.range(of: ", Device:", options: .backwards) {
                    port = String(info[..<r.lowerBound]).replacingOccurrences(of: "Hardware Port:", with: "")
                        .trimmingCharacters(in: .whitespaces)
                    device = String(info[r.upperBound...]).trimmingCharacters(in: .whitespaces)
                }
                index += 1
            }
            var service = NetService(name: name, device: device, port: port, disabled: marker == "*")
            applyState(&service)
            result.services.append(service)
        }
        return result
    }

    private static func applyState(_ service: inout NetService) {
        if service.disabled { service.state = .inactive; return }
        if service.isWiFi,
           let iface = CWWiFiClient.shared().interface(withName: service.device), !iface.powerOn() {
            service.state = .inactive
            return
        }
        if let address = ipv4(service.device) {
            service.address = address
            service.state = address.hasPrefix("169.254.") ? .selfAssigned : .connected
        } else {
            service.state = .disconnected
        }
    }

    static func ipv4(_ device: String) -> String? {
        guard !device.isEmpty, let store = SCDynamicStoreCreate(nil, "SysPrefsClassic" as CFString, nil, nil),
              let value = SCDynamicStoreCopyValue(store, "State:/Network/Interface/\(device)/IPv4" as CFString) as? [String: Any],
              let addresses = value["Addresses"] as? [String] else { return nil }
        return addresses.first
    }

    static func detail(for service: NetService, locationAllowed: Bool) -> NetDetail {
        var detail = NetDetail()
        for line in Shell.run(tool, ["-getinfo", service.name]).lines {
            if line.hasPrefix("DHCP Configuration") { detail.mode = .dhcp }
            else if line.hasPrefix("Manual Configuration") { detail.mode = .manual }
            else if line.hasPrefix("BOOTP Configuration") { detail.mode = .bootp }
            else if let value = value(of: "IP address:", in: line) { detail.ip = value }
            else if let value = value(of: "Subnet mask:", in: line) { detail.mask = value }
            else if let value = value(of: "Router:", in: line) { detail.router = value }
        }
        detail.manualDNS = Shell.run(tool, ["-getdnsservers", service.name]).lines.filter(isAddress)
        detail.searchDomains = Shell.run(tool, ["-getsearchdomains", service.name]).lines.filter { !$0.hasPrefix("There aren't") }
        if !detail.manualDNS.isEmpty {
            detail.effectiveDNS = detail.manualDNS
        } else if !service.device.isEmpty, service.state != .inactive {
            let dhcp = Shell.run("/usr/sbin/ipconfig", ["getoption", service.device, "domain_name_server"])
            detail.effectiveDNS = dhcp.out.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "," }).map(String.init).filter(isAddress)
        }
        if service.isWiFi, let iface = CWWiFiClient.shared().interface(withName: service.device) {
            detail.wifiPowered = iface.powerOn()
            if locationAllowed { detail.ssid = iface.ssid() }
        }
        return detail
    }

    private static func value(of key: String, in line: String) -> String? {
        guard line.hasPrefix(key) else { return nil }
        let value = line.dropFirst(key.count).trimmingCharacters(in: .whitespaces)
        return value == "none" || value.isEmpty ? nil : value
    }

    static func isAddress(_ text: String) -> Bool {
        var v4 = in_addr(), v6 = in6_addr()
        return inet_pton(AF_INET, text, &v4) == 1 || inet_pton(AF_INET6, text, &v6) == 1
    }

    static func isIPv4(_ text: String) -> Bool {
        var v4 = in_addr()
        return inet_pton(AF_INET, text, &v4) == 1
    }
}

// MARK: - Location permission (only requested on click)

@MainActor
private final class LocationRequester: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    @Published var status: CLAuthorizationStatus = .notDetermined

    override init() {
        super.init()
        manager.delegate = self
        status = manager.authorizationStatus
    }

    var allowed: Bool { status == .authorizedAlways }

    func request() { manager.requestWhenInUseAuthorization() }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let newStatus = manager.authorizationStatus
        Task { @MainActor in self.status = newStatus }
    }
}

// MARK: - Pane

struct NetworkPane: View {
    @State private var overview: NetOverview?
    @State private var selection: String?
    @State private var detail: NetDetail?
    @State private var overviewToken = 0
    @State private var detailToken = 0
    @State private var showAdvanced = false
    @StateObject private var location = LocationRequester()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let overview {
                HStack {
                    Text("Location:")
                    Picker("Location:", selection: Binding(get: { overview.currentLocation }, set: switchLocation)) {
                        ForEach(overview.locations, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .searchTarget("network.location")
                    Spacer()
                }

                HStack(alignment: .top, spacing: 14) {
                    serviceList(overview.services)
                        .frame(width: 180)
                    Group {
                        if let service = selectedService {
                            ServiceDetailView(service: service, detail: detail, location: location,
                                              onToggleWiFi: toggleWiFi,
                                              onAdvanced: { showAdvanced = true })
                        } else {
                            Text("No network service selected").foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .frame(height: 400)
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 200)
            }
        }
        .task(id: overviewToken) {
            let loaded = await Task.detached(priority: .userInitiated) { NetLoader.overview() }.value
            overview = loaded
            if selection == nil || !loaded.services.contains(where: { $0.name == selection }) {
                selection = loaded.services.first(where: { $0.isWiFi })?.name ?? loaded.services.first?.name
            }
        }
        .task(id: "\(selection ?? "")|\(detailToken)|\(overviewToken)|\(location.status.rawValue)") {
            guard let service = selectedService else { detail = nil; return }
            let allowed = location.allowed
            let loaded = await Task.detached(priority: .userInitiated) { NetLoader.detail(for: service, locationAllowed: allowed) }.value
            if service.name == selection { detail = loaded }
        }
        .sheet(isPresented: $showAdvanced) {
            if let service = selectedService, let detail {
                AdvancedSheet(service: service, original: detail) {
                    showAdvanced = false
                    detailToken += 1
                    overviewToken += 1
                } onCancel: { showAdvanced = false }
            }
        }
    }

    private var selectedService: NetService? {
        overview?.services.first { $0.name == selection }
    }

    private func serviceList(_ services: [NetService]) -> some View {
        List(selection: Binding(get: { selection }, set: { selection = $0; detail = nil })) {
            ForEach(services) { service in
                HStack(spacing: 8) {
                    Image(systemName: Self.icon(for: service))
                        .frame(width: 20)
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(service.name).lineLimit(1)
                        HStack(spacing: 4) {
                            Circle().fill(service.state.color).frame(width: 7, height: 7)
                            Text(Self.statusText(service)).font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                    }
                }
                .tag(service.name)
            }
        }
        .listStyle(.bordered)
        .searchTarget("network.service-list")
    }

    fileprivate static func icon(for service: NetService) -> String {
        let port = service.port.lowercased()
        if service.isWiFi { return "wifi" }
        if port.contains("thunderbolt bridge") { return "point.3.connected.trianglepath.dotted" }
        if port.contains("iphone") { return "iphone" }
        if port.contains("vpn") || port.contains("tailscale") || port.contains("ipn") { return "network.badge.shield.half.filled" }
        if port.contains("bluetooth") { return "personalhotspot" }
        if port.contains("monitor") { return "display" }
        return "cable.connector.horizontal"
    }

    fileprivate static func statusText(_ service: NetService) -> String {
        if service.disabled { return service.isWiFi ? "Off" : "Inactive" }
        switch service.state {
        case .connected: return "Connected"
        case .selfAssigned: return "Self-Assigned IP"
        case .disconnected: return "Not Connected"
        case .inactive: return service.isWiFi ? "Off" : "Inactive"
        }
    }

    private func switchLocation(_ name: String) {
        guard name != overview?.currentLocation else { return }
        let ok = Shell.runAdminReporting("/usr/sbin/networksetup -switchtolocation " + Shell.quote(name))
        _ = ok
        overviewToken += 1
    }

    private func toggleWiFi(_ service: NetService, _ on: Bool) {
        let device = service.device
        Task {
            await Task.detached {
                var done = false
                if let iface = CWWiFiClient.shared().interface(withName: device) {
                    do { try iface.setPower(on); done = true } catch {}
                }
                if !done { Shell.run("/usr/sbin/networksetup", ["-setairportpower", device, on ? "on" : "off"]) }
            }.value
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            overviewToken += 1
        }
    }
}

// MARK: - Detail

private struct ServiceDetailView: View {
    let service: NetService
    let detail: NetDetail?
    @ObservedObject var location: LocationRequester
    let onToggleWiFi: (NetService, Bool) -> Void
    let onAdvanced: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            statusBlock
            if let detail {
                PrefForm {
                    PrefRow("Configure IPv4:") { Text(detail.modeText) }
                        .searchTarget("network.configure-ipv4")
                    PrefRow("IP Address:") { selectable(detail.ip) }
                        .searchTarget("network.ip-address")
                    PrefRow("Subnet Mask:") { selectable(detail.mask) }
                        .searchTarget("network.subnet-mask")
                    PrefRow("Router:") { selectable(detail.router) }
                        .searchTarget("network.router")
                    PrefRow("DNS Server:") { selectable(detail.effectiveDNS.joined(separator: ", ")) }
                        .searchTarget("network.dns-servers")
                    PrefRow("Search Domains:") { selectable(detail.searchDomains.joined(separator: ", ")) }
                        .searchTarget("network.search-domains")
                    if service.isWiFi { ssidRow(detail) }
                }
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 60)
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button("Advanced…", action: onAdvanced)
                    .disabled(detail == nil || service.disabled)
                    .help(service.disabled ? "This service is disabled. Enable it in System Settings to edit it." : "")
                    .searchTarget("network.advanced")
                    .searchTarget("network.manual-ip", bookmarkable: false)
                    .searchTarget("network.edit-dns-servers", bookmarkable: false)
                    .searchTarget("network.edit-search-domains", bookmarkable: false)
            }
        }
    }

    private func selectable(_ text: String) -> some View {
        Text(text.isEmpty ? "—" : text).textSelection(.enabled).foregroundStyle(.secondary)
    }

    private var statusBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("Status:").fontWeight(.semibold)
                Circle().fill(service.state.color).frame(width: 9, height: 9)
                Text(NetworkPane.statusText(service) == "Inactive" && service.isWiFi ? "Off" : NetworkPane.statusText(service))
                    .fontWeight(.semibold)
                Spacer()
                if service.isWiFi, let powered = detail?.wifiPowered {
                    Button(powered ? "Turn Wi-Fi Off" : "Turn Wi-Fi On") { onToggleWiFi(service, !powered) }
                        .searchTarget("network.wifi-power")
                }
            }
            NoteText(description)
        }
        .searchTarget("network.status")
    }

    private var description: String {
        let ssid = detail?.ssid
        switch service.state {
        case .connected:
            if service.isWiFi, let ssid {
                return "Wi-Fi is connected to \(ssid) and has the IP address \(service.address ?? "")."
            }
            return "\(service.name) is currently active and has the IP address \(service.address ?? "")."
        case .selfAssigned:
            return "\(service.name) has a self-assigned IP address and may not be able to connect to the Internet."
        case .disconnected:
            return "\(service.name) is not connected."
        case .inactive:
            if service.isWiFi, detail?.wifiPowered == false { return "Wi-Fi is turned off." }
            return "\(service.name) is inactive."
        }
    }

    @ViewBuilder
    private func ssidRow(_ detail: NetDetail) -> some View {
        PrefRow("Network Name:") {
            if let ssid = detail.ssid {
                Text(ssid).foregroundStyle(.secondary).textSelection(.enabled)
            } else if location.status == .denied || location.status == .restricted {
                VStack(alignment: .trailing, spacing: 3) {
                    Text("Unavailable — requires Location Services").foregroundStyle(.secondary)
                    Button("Open Location Settings…") { DeepLink.openPrivacy("Privacy_LocationServices") }
                        .controlSize(.small)
                }
            } else if !location.allowed {
                VStack(alignment: .trailing, spacing: 3) {
                    Text("Unavailable — requires Location Services").foregroundStyle(.secondary)
                    Button("Allow Location Access…") { location.request() }.controlSize(.small)
                }
            } else {
                Text(detail.wifiPowered == true ? "Not connected" : "—").foregroundStyle(.secondary)
            }
        }
        .searchTarget("network.network-name")
        .searchTarget("network.location-services-for-wifi", bookmarkable: false)
    }
}

// MARK: - Advanced sheet

private struct Entry: Identifiable, Hashable {
    let id = UUID()
    var text: String
}

private struct AdvancedSheet: View {
    let service: NetService
    let original: NetDetail
    let onDone: () -> Void
    let onCancel: () -> Void

    private enum Tab: Hashable { case tcpip, dns }

    @State private var tab: Tab = .tcpip
    @State private var useDHCP = true
    @State private var ip = ""
    @State private var mask = ""
    @State private var router = ""
    @State private var dns: [Entry] = []
    @State private var domains: [Entry] = []
    @State private var modeTouched = false

    init(service: NetService, original: NetDetail, onDone: @escaping () -> Void, onCancel: @escaping () -> Void) {
        self.service = service
        self.original = original
        self.onDone = onDone
        self.onCancel = onCancel
        _useDHCP = State(initialValue: original.mode != .manual)
        _ip = State(initialValue: original.ip)
        _mask = State(initialValue: original.mask)
        _router = State(initialValue: original.router)
        _dns = State(initialValue: original.manualDNS.map { Entry(text: $0) })
        _domains = State(initialValue: original.searchDomains.map { Entry(text: $0) })
    }

    var body: some View {
        VStack(spacing: 14) {
            Text(service.name).font(.headline)
            PrefTabView(selection: $tab) {
                tcpip.padding(16).prefTab("TCP/IP", tag: Tab.tcpip)
                dnsTab.padding(16).prefTab("DNS", tag: Tab.dns)
            }
            .frame(width: 440, height: 290)
            HStack {
                NoteText("Changes require an administrator password.")
                Spacer()
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
                Button("OK", action: apply).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
    }

    private var tcpip: some View {
        PrefForm {
            Picker("Configure IPv4:", selection: Binding(get: { useDHCP }, set: { useDHCP = $0; modeTouched = true })) {
                Text("Using DHCP").tag(true)
                Text("Manually").tag(false)
            }
            .fixedSize()
            if original.mode != .dhcp && original.mode != .manual {
                NoteText("The current IPv4 setup is neither DHCP nor a manual address. Choose a setting to replace it.")
            }
            if useDHCP {
                PrefRow("IPv4 Address:") { Text(original.ip.isEmpty ? "—" : original.ip).foregroundStyle(.secondary) }
                PrefRow("Subnet Mask:") { Text(original.mask.isEmpty ? "—" : original.mask).foregroundStyle(.secondary) }
                PrefRow("Router:") { Text(original.router.isEmpty ? "—" : original.router).foregroundStyle(.secondary) }
            } else {
                TextField("IPv4 Address:", text: $ip).frame(width: 180)
                TextField("Subnet Mask:", text: $mask).frame(width: 180)
                TextField("Router:", text: $router).frame(width: 180)
            }
        }
    }

    private var dnsTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("DNS Servers:")
                    EntryList(items: $dns, placeholder: "e.g. 8.8.8.8")
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Search Domains:")
                    EntryList(items: $domains, placeholder: "e.g. example.com")
                }
            }
            NoteText("Leave DNS Servers empty to use the servers your network provides automatically.")
        }
    }

    private func apply() {
        let dnsList = dns.map { $0.text.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let domainList = domains.map { $0.text.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if let bad = dnsList.first(where: { !NetLoader.isAddress($0) }) {
            AppModel.shared.showError("“\(bad)” is not a valid DNS server address.")
            return
        }
        var commands: [String] = []
        let svc = Shell.quote(service.name)
        let tool = "/usr/sbin/networksetup"

        if useDHCP {
            if original.mode == .manual || (modeTouched && original.mode != .dhcp) { commands.append("\(tool) -setdhcp \(svc)") }
        } else {
            let i = ip.trimmingCharacters(in: .whitespaces)
            let m = mask.trimmingCharacters(in: .whitespaces)
            let r = router.trimmingCharacters(in: .whitespaces)
            guard NetLoader.isIPv4(i), NetLoader.isIPv4(m), NetLoader.isIPv4(r) else {
                AppModel.shared.showError("Enter a valid IPv4 address, subnet mask and router.")
                return
            }
            if original.mode != .manual || i != original.ip || m != original.mask || r != original.router {
                commands.append("\(tool) -setmanual \(svc) \(Shell.quote(i)) \(Shell.quote(m)) \(Shell.quote(r))")
            }
        }
        if dnsList != original.manualDNS {
            commands.append("\(tool) -setdnsservers \(svc) " + (dnsList.isEmpty ? "Empty" : dnsList.map(Shell.quote).joined(separator: " ")))
        }
        if domainList != original.searchDomains {
            commands.append("\(tool) -setsearchdomains \(svc) " + (domainList.isEmpty ? "Empty" : domainList.map(Shell.quote).joined(separator: " ")))
        }
        guard !commands.isEmpty else { onCancel(); return }
        if Shell.runAdminReporting(commands.joined(separator: " && ")) { onDone() }
    }
}

private struct EntryList: View {
    @Binding var items: [Entry]
    let placeholder: String

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach($items) { $item in
                        HStack(spacing: 4) {
                            TextField(placeholder, text: $item.text).textFieldStyle(.plain)
                            Button { items.removeAll { $0.id == item.id } } label: {
                                Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        Divider()
                    }
                }
            }
            .frame(height: 140)
            Divider()
            HStack {
                Button { items.append(Entry(text: "")) } label: { Image(systemName: "plus") }
                    .buttonStyle(.borderless)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                Spacer()
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.secondary.opacity(0.4)))
        .frame(width: 190)
    }
}
