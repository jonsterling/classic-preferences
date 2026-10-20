import SwiftUI
import IOBluetooth
import SystemConfiguration

// MARK: - Model

private struct BTDevice: Identifiable {
    var id: String { address }
    let address: String
    let name: String
    let connected: Bool
    let symbol: String
    let device: IOBluetoothDevice
}

private enum BTLoader {
    /// Reads paired devices. IOBluetooth is used from the main thread only.
    @MainActor
    static func devices() -> [BTDevice] {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        return paired.map { device in
            let name = device.nameOrAddress ?? device.addressString ?? "Unknown Device"
            return BTDevice(address: device.addressString ?? name, name: name, connected: device.isConnected(),
                            symbol: symbol(for: device, name: name), device: device)
        }
        .sorted { ($0.connected ? 0 : 1, $0.name.lowercased()) < ($1.connected ? 0 : 1, $1.name.lowercased()) }
    }

    static func symbol(for device: IOBluetoothDevice, name: String) -> String {
        let lower = name.lowercased()
        if lower.contains("airpods max") { return "airpodsmax" }
        if lower.contains("airpods pro") { return "airpodspro" }
        if lower.contains("airpods") { return "airpods" }
        if lower.contains("trackpad") { return "rectangle.and.hand.point.up.left" }
        if lower.contains("mouse") || lower.contains("mx master") { return "computermouse" }
        if lower.contains("keyboard") || lower.contains("keys") { return "keyboard" }
        if lower.contains("watch") { return "applewatch" }
        if lower.contains("controller") || lower.contains("gamepad") { return "gamecontroller" }
        if lower.contains("iphone") { return "iphone" }
        if lower.contains("ipad") { return "ipad" }
        if lower.contains("macbook") { return "laptopcomputer" }
        if lower.contains("speaker") || lower.contains("homepod") { return "hifispeaker" }

        let major = device.deviceClassMajor
        let minor = device.deviceClassMinor
        switch major {
        case 0x01: return "desktopcomputer"
        case 0x02: return "iphone"
        case 0x04:
            switch minor {
            case 0x01, 0x02, 0x06: return "headphones"
            case 0x05, 0x0A: return "hifispeaker"
            case 0x0B...0x0E: return "tv"
            default: return "headphones"
            }
        case 0x05:
            switch minor & 0x30 {
            case 0x10: return "keyboard"
            case 0x20: return "computermouse"
            case 0x30: return "keyboard"
            default:
                return minor & 0x0F == 0x01 || minor & 0x0F == 0x02 ? "gamecontroller" : "keyboard"
            }
        case 0x06: return "printer"
        case 0x07: return "applewatch"
        default: return "dot.radiowaves.left.and.right"
        }
    }
}

// MARK: - Pane

struct BluetoothPane: View {
    @State private var power: Bool?
    @State private var devices: [BTDevice] = []
    @State private var loaded = false
    @State private var busy: Set<String> = []
    @State private var computerName = ""

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            left.frame(width: 190)
            right.frame(maxWidth: .infinity)
        }
        .frame(height: 380)
        .task {
            computerName = (SCDynamicStoreCopyComputerName(nil, nil) as String?) ?? Host.current().localizedName ?? ""
            // Poll lightly so connection state follows changes made elsewhere.
            while !Task.isCancelled {
                refresh()
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
    }

    private var isOn: Bool { power ?? false }

    // MARK: Left column

    private var left: some View {
        VStack(spacing: 12) {
            BluetoothGlyph(on: isOn).frame(width: 96, height: 96).padding(.top, 20)
            Text("Bluetooth: \(power == nil ? "Unavailable" : (isOn ? "On" : "Off"))").fontWeight(.semibold)
                .searchTarget("bluetooth.status")
            if let power {
                Button(power ? "Turn Bluetooth Off" : "Turn Bluetooth On") { setPower(!power) }
                    .searchTarget("bluetooth.power")
            }
            if isOn, !computerName.isEmpty {
                NoteText("This Mac is named “\(computerName)”.").multilineTextAlignment(.center)
                    .searchTarget("bluetooth.discoverable-name")
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Right column

    private var right: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Devices").fontWeight(.semibold)
            ZStack {
                RoundedRectangle(cornerRadius: 4).fill(Color(nsColor: .textBackgroundColor))
                if !loaded {
                    ProgressView().controlSize(.small)
                } else if power == false {
                    Text("Bluetooth is turned off.").foregroundStyle(.secondary)
                } else if power == nil {
                    Text("Bluetooth is unavailable.").foregroundStyle(.secondary)
                } else if devices.isEmpty {
                    Text("No paired devices").foregroundStyle(.secondary)
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(devices) { device in
                                row(device)
                                Divider()
                            }
                        }
                    }
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.4)))
            .frame(maxHeight: .infinity)
            .searchTarget("bluetooth.device-list")

            SystemSettingsLink(title: "Pair new devices or remove paired devices…",
                               paneID: "com.apple.BluetoothSettings",
                               detail: "Pairing and removal are only available in System Settings.")
                .searchTarget("bluetooth.pair-remove")
        }
    }

    private func row(_ device: BTDevice) -> some View {
        HStack(spacing: 10) {
            Image(systemName: device.symbol)
                .font(.system(size: 18))
                .frame(width: 34, height: 34)
                .background(Circle().fill(device.connected ? Color.accentColor : Color.secondary.opacity(0.45)))
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 1) {
                Text(device.name).lineLimit(1)
                Text(device.connected ? "Connected" : "Not Connected")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            if busy.contains(device.id) {
                ProgressView().controlSize(.small)
            } else {
                Button(device.connected ? "Disconnect" : "Connect") { toggle(device) }
                    .controlSize(.small)
                    .disabled(!isOn)
                    .searchTarget("bluetooth.connect-disconnect", bookmarkable: false)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
    }

    // MARK: Actions

    private func refresh() {
        power = PrivateAPI.bluetoothPower
        devices = BTLoader.devices()
        loaded = true
    }

    private func setPower(_ on: Bool) {
        guard PrivateAPI.bluetoothPower != nil else {
            AppModel.shared.showError("Bluetooth can't be switched on or off from this app on this Mac. Use System Settings instead.")
            return
        }
        PrivateAPI.setBluetoothPower(on)
        power = on
        Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            refresh()
        }
    }

    private func toggle(_ device: BTDevice) {
        busy.insert(device.id)
        let target = device.device
        let connect = !device.connected
        DispatchQueue.global(qos: .userInitiated).async {
            let status = connect ? target.openConnection() : target.closeConnection()
            DispatchQueue.main.async {
                busy.remove(device.id)
                refresh()
                if status != kIOReturnSuccess {
                    AppModel.shared.showError(connect
                        ? "Could not connect to “\(device.name)”. Make sure the device is turned on and in range."
                        : "Could not disconnect from “\(device.name)”.")
                }
            }
        }
    }
}

// MARK: - Bluetooth rune icon

private struct BluetoothGlyph: View {
    let on: Bool

    var body: some View {
        ZStack {
            Circle().fill(on ? Color(red: 0.0, green: 0.48, blue: 0.95) : Color.secondary.opacity(0.5))
            RuneShape()
                .stroke(Color.white, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                .padding(26)
        }
    }
}

private struct RuneShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        var path = Path()
        path.move(to: p(0.05, 0.28))
        path.addLine(to: p(0.95, 0.72))
        path.addLine(to: p(0.5, 1.0))
        path.addLine(to: p(0.5, 0.0))
        path.addLine(to: p(0.95, 0.28))
        path.addLine(to: p(0.05, 0.72))
        return path
    }
}
