import SwiftUI

struct DateTimePane: View {
    var body: some View {
        PrefTabView {
            DateTab().prefTab("Date & Time")
            TimeZoneTab().prefTab("Time Zone")
            ClockTab().prefTab("Clock")
        }
    }
}

// MARK: - Date & Time

private struct DateTab: View {
    @State private var networkTime: Bool?
    @State private var server = ""
    @State private var serverField = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(spacing: 4) {
                    Text(context.date, format: .dateTime.hour().minute().second())
                        .font(.system(size: 40, weight: .light).monospacedDigit())
                    Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide).year())
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 8)
            .searchTarget("datetime.current-date-and-time")

            Divider()

            PrefForm {
                PrefRow("Set date and time automatically:") {
                    HStack(spacing: 8) {
                        switch networkTime {
                        case .some(true): StatusDot(true, "On")
                        case .some(false): StatusDot(false, "Off")
                        case .none: Text("Unknown").foregroundStyle(.secondary)
                        }
                        if let on = networkTime {
                            Button(on ? "Turn Off" : "Turn On") { setNetworkTime(!on) }.controlSize(.small)
                        } else {
                            Button("Check") { check() }.controlSize(.small)
                        }
                    }
                }
                .searchTarget("datetime.set-automatically")
                PrefRow("Time server:") {
                    HStack {
                        TextField("", text: $serverField, prompt: Text("time.apple.com"))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 220)
                        Button("Set") { setServer() }
                            .controlSize(.small)
                            .disabled(serverField.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                .searchTarget("datetime.time-server")
            }

            NoteText("Whether network time is on can only be read with administrator rights, so checking or changing it asks for your password. Some versions of macOS may not accept a custom time server.")
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(height: 320)
        .onAppear(perform: readServer)
    }

    private func readServer() {
        guard let conf = try? String(contentsOfFile: "/etc/ntp.conf", encoding: .utf8) else { return }
        let line = conf.split(separator: "\n").first { $0.hasPrefix("server ") }
        server = line.map { String($0.dropFirst("server ".count)).trimmingCharacters(in: .whitespaces) } ?? ""
        if serverField.isEmpty { serverField = server }
    }

    private func check() {
        let result = Shell.runAdmin("/usr/sbin/systemsetup -getusingnetworktime")
        if result.ok {
            networkTime = result.out.lowercased().hasSuffix("on")
        } else if !result.wasCanceled {
            AppModel.shared.showError(result.err)
        }
    }

    private func setNetworkTime(_ on: Bool) {
        if Shell.runAdminReporting("/usr/sbin/systemsetup -setusingnetworktime \(on ? "on" : "off")") {
            networkTime = on
        }
    }

    private func setServer() {
        let host = serverField.trimmingCharacters(in: .whitespaces)
        if Shell.runAdminReporting("/usr/sbin/systemsetup -setnetworktimeserver " + Shell.quote(host)) {
            server = host
        }
    }
}

// MARK: - Time Zone

private struct TimeZoneTab: View {
    @State private var current = TimeZone.current
    @State private var automatic: Bool?
    @State private var area = "Europe"
    @State private var zoneID = TimeZone.current.identifier

    private static let grouped: [String: [String]] = {
        var map: [String: [String]] = [:]
        for id in TimeZone.knownTimeZoneIdentifiers {
            let parts = id.split(separator: "/", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            map[parts[0], default: []].append(id)
        }
        return map.mapValues { $0.sorted() }
    }()

    private static var areas: [String] { grouped.keys.sorted() }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(spacing: 4) {
                    Text(Self.cityName(current.identifier)).font(.system(size: 28, weight: .light))
                    Text("\(current.localizedName(for: .standard, locale: .current) ?? current.identifier) (\(current.abbreviation(for: context.date) ?? ""))")
                        .foregroundStyle(.secondary)
                    Text(offsetString(current.secondsFromGMT(for: context.date)) + " from UTC")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 8)
            .searchTarget("datetime.current-time-zone")

            Divider()

            PrefForm {
                PrefRow("Set time zone automatically using your current location:") {
                    HStack(spacing: 8) {
                        switch automatic {
                        case .some(true): StatusDot(true, "On")
                        case .some(false): StatusDot(false, "Off")
                        case .none: Text("Unknown").foregroundStyle(.secondary)
                        }
                        if let on = automatic {
                            Button(on ? "Turn Off" : "Turn On") { setAutomatic(!on) }.controlSize(.small)
                        } else {
                            Button("Turn On") { setAutomatic(true) }.controlSize(.small)
                        }
                    }
                }
                .searchTarget("datetime.automatic-time-zone")

                Picker("Region:", selection: $area) {
                    ForEach(Self.areas, id: \.self) { Text($0).tag($0) }
                }
                .fixedSize()
                .disabled(automatic == true)
                .onChange(of: area) { _, new in
                    if let first = Self.grouped[new]?.first, !(Self.grouped[new]?.contains(zoneID) ?? false) { zoneID = first }
                }
                .searchTarget("datetime.region")

                PrefRow("Closest city:") {
                    HStack {
                        Picker("", selection: $zoneID) {
                            ForEach(Self.grouped[area] ?? [], id: \.self) { Text(Self.cityName($0)).tag($0) }
                        }
                        .labelsHidden()
                        .fixedSize()
                        Button("Set Time Zone") { setZone() }
                            .controlSize(.small)
                            .disabled(zoneID == current.identifier)
                    }
                    .disabled(automatic == true)
                }
                .searchTarget("datetime.closest-city")
            }

            NoteText("Changing the time zone requires an administrator password. Automatic time zones also need Location Services to be enabled for System Services in Privacy & Security."
                     + (automatic == true ? " Turn off the automatic time zone to choose one yourself." : ""))
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(height: 320)
        .onAppear(perform: load)
    }

    private func load() {
        NSTimeZone.resetSystemTimeZone()
        current = TimeZone.current
        zoneID = current.identifier
        area = zoneID.split(separator: "/").first.map(String.init) ?? "Europe"
        if Self.grouped[area] == nil { area = Self.areas.first ?? "Europe" }
        if FileManager.default.isReadableFile(atPath: "/Library/Preferences/com.apple.timezone.auto.plist"),
           let dict = NSDictionary(contentsOfFile: "/Library/Preferences/com.apple.timezone.auto.plist") {
            automatic = (dict["Active"] as? NSNumber)?.boolValue
        }
    }

    private func setZone() {
        if Shell.runAdminReporting("/usr/sbin/systemsetup -settimezone " + Shell.quote(zoneID)) {
            NSTimeZone.resetSystemTimeZone()
            current = TimeZone.current
        }
    }

    private func setAutomatic(_ on: Bool) {
        if Shell.runAdminReporting("/usr/bin/defaults write /Library/Preferences/com.apple.timezone.auto Active -bool \(on ? "true" : "false")") {
            automatic = on
        }
    }

    private static func cityName(_ id: String) -> String {
        (id.split(separator: "/").last.map(String.init) ?? id).replacingOccurrences(of: "_", with: " ")
    }

    private func offsetString(_ seconds: Int) -> String {
        let sign = seconds < 0 ? "−" : "+"
        let abs = Swift.abs(seconds)
        return String(format: "%@%d:%02d", sign, abs / 3600, (abs % 3600) / 60)
    }
}

// MARK: - Clock

private struct ClockTab: View {
    private let clock = "com.apple.menuextra.clock"
    private let kicks: [Kick] = [.controlCenter]
    @State private var analog = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PrefForm {
                DefaultsPicker(title: "Clock options:", domain: clock, key: "IsAnalog", defaultValue: false,
                               options: [(false, "Digital"), (true, "Analog")],
                               style: .radioHorizontal, kicks: kicks, onChange: { analog = $0 == true })
                    .searchTarget("datetime.clock-style")
                Section {
                    DefaultsToggle(title: "Display the time with seconds", domain: clock, key: "ShowSeconds", kicks: kicks)
                        .searchTarget("datetime.show-seconds")
                    DefaultsToggle(title: "Show AM/PM", domain: clock, key: "ShowAMPM", defaultValue: true, kicks: kicks)
                        .searchTarget("datetime.show-am-pm")
                    DefaultsToggle(title: "Show the day of the week", domain: clock, key: "ShowDayOfWeek", defaultValue: true, kicks: kicks)
                        .searchTarget("datetime.show-day-of-week")
                    DefaultsToggle(title: "Flash the time separators", domain: clock, key: "FlashDateSeparators", kicks: kicks)
                        .searchTarget("datetime.flash-time-separators")
                }
                .disabled(analog)
                DefaultsPicker(title: "Show the date:", domain: clock, key: "ShowDate", defaultValue: 0,
                               options: [(0, "When space allows"), (1, "Always"), (2, "Never")], kicks: kicks)
                    .searchTarget("datetime.show-date")
            }
            NoteText("These settings apply to the clock in the menu bar. The time options are for the digital clock only. Control Center restarts when you change one.")
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(height: 320)
    }
}
