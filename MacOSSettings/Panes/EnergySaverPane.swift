import SwiftUI

// MARK: - pmset snapshot

fileprivate struct PowerSnapshot {
    var battery: [String: Int] = [:]
    var ac: [String: Int] = [:]
    var caps: Set<String> = []
    var hasBattery = false
    var statusLine = ""
    var sched = ""

    func values(for scope: PowerScope) -> [String: Int] {
        switch scope {
        case .battery: return battery
        case .adapter, .all: return ac
        }
    }

    static func load() async -> PowerSnapshot {
        var snap = PowerSnapshot()
        async let custom = Shell.runAsync("/usr/bin/pmset", ["-g", "custom"])
        async let batt = Shell.runAsync("/usr/bin/pmset", ["-g", "batt"])
        async let sched = Shell.runAsync("/usr/bin/pmset", ["-g", "sched"])
        async let cap = Shell.runAsync("/usr/bin/pmset", ["-g", "cap"])
        let (c, b, s, k) = await (custom, batt, sched, cap)

        var section: String?
        for line in c.out.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasSuffix(":") { section = String(trimmed.dropLast()); continue }
            let parts = trimmed.split(separator: " ", maxSplits: 1).map(String.init)
            guard parts.count == 2, let first = parts[1].split(separator: " ").first, let n = Int(first) else { continue }
            if section == "Battery Power" { snap.battery[parts[0]] = n }
            else if section == "AC Power" { snap.ac[parts[0]] = n }
        }
        for line in k.out.split(separator: "\n") where !line.hasSuffix(":") {
            snap.caps.insert(line.trimmingCharacters(in: .whitespaces))
        }
        snap.hasBattery = b.out.contains("InternalBattery")
        snap.statusLine = parseBattery(b.out)
        snap.sched = s.out
        return snap
    }

    private static func parseBattery(_ text: String) -> String {
        guard let line = text.split(separator: "\n").first(where: { $0.contains("InternalBattery") }) else { return "" }
        // "-InternalBattery-0 (id=…)\t80%; AC attached; not charging present: true"
        let tail = line.split(separator: "\t", maxSplits: 1).last.map(String.init) ?? String(line)
        let fields = tail.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let percent = fields.first else { return "" }
        var parts = ["Battery: \(percent)"]
        if fields.count > 1 { parts.append(fields[1].replacingOccurrences(of: "AC attached", with: "power adapter connected")) }
        if fields.count > 2 {
            let status = fields[2].replacingOccurrences(of: " present: true", with: "").replacingOccurrences(of: " present: false", with: "")
            // pmset reports "0:00 remaining" when fully charged and "(no estimate)" while calculating; neither helps.
            if !status.hasPrefix("0:00"), !status.contains("no estimate") { parts.append(status) }
        }
        return parts.joined(separator: " — ")
    }
}

fileprivate enum PowerScope {
    case battery, adapter, all

    var flag: String {
        switch self {
        case .battery: return "-b"
        case .adapter: return "-c"
        case .all: return "-a"
        }
    }
}

// MARK: - Pane

struct EnergySaverPane: View {
    @State private var showSchedule = false

    var body: some View {
        AsyncContent(load: { await PowerSnapshot.load() }) { snap, reload in
            VStack(alignment: .leading, spacing: 12) {
                if !snap.statusLine.isEmpty {
                    Text(snap.statusLine).font(.system(size: 12)).foregroundStyle(.secondary)
                        .searchTarget("energy.battery-status")
                }

                if snap.hasBattery {
                    PrefTabView {
                        PowerPage(snap: snap, scope: .battery, reload: reload)
                            .prefTab("Battery")
                        PowerPage(snap: snap, scope: .adapter, reload: reload)
                            .prefTab("Power Adapter")
                    }
                } else {
                    PowerPage(snap: snap, scope: .all, reload: reload)
                }

                HStack {
                    Spacer()
                    Button("Schedule…") { showSchedule = true }
                        .searchTarget("energy.schedule")
                        .searchTarget("energy.schedule-start-up-or-wake", bookmarkable: false)
                        .searchTarget("energy.schedule-sleep-shut-down", bookmarkable: false)
                        .searchTarget("energy.cancel-repeating-events", bookmarkable: false)
                }
                .sheet(isPresented: $showSchedule, onDismiss: reload) {
                    ScheduleSheet(initialText: snap.sched)
                }
            }
        }
    }
}

// MARK: - One page of settings

private let displaySleepStops = [1, 2, 3, 4, 5, 10, 15, 20, 30, 45, 60, 90, 120, 150, 180, 0]

private func sleepLabel(_ minutes: Int) -> String {
    if minutes == 0 { return "Never" }
    if minutes < 60 { return minutes == 1 ? "1 min" : "\(minutes) min" }
    let h = Double(minutes) / 60
    if minutes % 60 == 0 { return h == 1 ? "1 hr" : "\(Int(h)) hrs" }
    return String(format: "%.1f hrs", h)
}

private struct PowerPage: View {
    let snap: PowerSnapshot
    let scope: PowerScope
    let reload: () -> Void

    @State private var stopIndex: Double = 0
    @State private var dragging = false

    /// Slider positions (indexes into `displaySleepStops`) that get a caption.
    private static let tickStops: [(Int, String)] = [(0, "1 min"), (6, "15 min"), (10, "1 hr"), (15, "Never")]

    private var values: [String: Int] { snap.values(for: scope) }

    /// The slider's value; when the system's real value isn't one of the stops, shows that value instead of the nearest stop.
    private var currentSleepLabel: String {
        let actual = values["displaysleep"] ?? 0
        if !dragging, Int(stopIndex) == indexForDisplaySleep(actual) { return sleepLabel(actual) }
        return sleepLabel(displaySleepStops[Int(stopIndex)])
    }
    private func has(_ key: String) -> Bool { snap.caps.contains(key) || values[key] != nil }

    var body: some View {
        PrefForm {
            if has("displaysleep") {
                PrefRow("Turn display off after:") {
                    VStack(alignment: .leading, spacing: 2) {
                        Slider(value: $stopIndex, in: 0...Double(displaySleepStops.count - 1), step: 1) { editing in
                            dragging = editing
                            if !editing { commitDisplaySleep() }
                        }
                        .frame(width: 300)
                        // Captions sit at the slider positions of their stops (the thumb is inset by about 8 pt).
                        ZStack(alignment: .leading) {
                            ForEach(Self.tickStops, id: \.1) { index, label in
                                Text(label)
                                    .fixedSize()
                                    .position(x: 8 + 284 * CGFloat(index) / CGFloat(displaySleepStops.count - 1), y: 6)
                            }
                        }
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .frame(width: 300, height: 12)
                        // Only show the value when it isn't already one of the tick labels.
                        let current = currentSleepLabel
                        if !Self.tickStops.map(\.1).contains(current) {
                            Text(current).font(.system(size: 11, weight: .medium))
                        }
                    }
                }
                .searchTarget("energy.turn-display-off")
            }

            Divider()

            Section {
                if has("sleep") {
                    Toggle("Prevent your Mac from automatically sleeping when the display is off",
                           isOn: Binding(get: { values["sleep"] == 0 }, set: setPreventSleep))
                    .searchTarget("energy.prevent-sleep")
                }
                if has("disksleep") {
                    Toggle("Put hard disks to sleep when possible",
                           isOn: Binding(get: { (values["disksleep"] ?? 0) != 0 }, set: { set("disksleep", $0 ? 10 : 0) }))
                    .searchTarget("energy.hard-disks-sleep")
                }
                if has("womp") {
                    Toggle("Wake for network access",
                           isOn: Binding(get: { values["womp"] == 1 }, set: { set("womp", $0 ? 1 : 0) }))
                    .searchTarget("energy.wake-for-network-access")
                }
                if has("powernap") {
                    Toggle("Enable Power Nap",
                           isOn: Binding(get: { values["powernap"] == 1 }, set: { set("powernap", $0 ? 1 : 0) }))
                    .searchTarget("energy.power-nap")
                }
                if scope != .battery && has("autorestart") {
                    Toggle("Start up automatically after a power failure",
                           isOn: Binding(get: { values["autorestart"] == 1 }, set: { set("autorestart", $0 ? 1 : 0) }))
                    .searchTarget("energy.start-after-power-failure")
                }
                if has("lowpowermode") {
                    Toggle("Low Power Mode",
                           isOn: Binding(get: { lowPowerOn }, set: setLowPower))
                    .searchTarget("energy.low-power-mode")
                }
            }
        }
        .padding(.top, 8)
        .onAppear { stopIndex = Double(indexForDisplaySleep(values["displaysleep"] ?? 0)) }
    }

    private func indexForDisplaySleep(_ minutes: Int) -> Int {
        if let exact = displaySleepStops.firstIndex(of: minutes) { return exact }
        // Between stops: choose the nearest non-zero one.
        let candidates = displaySleepStops.enumerated().filter { $0.element != 0 }
        return candidates.min(by: { abs($0.element - minutes) < abs($1.element - minutes) })?.offset ?? 0
    }

    /// Newer Macs report Low Power Mode as `powermode` (1 = low, 2 = high power); older ones as `lowpowermode`.
    private var usesPowerMode: Bool { values["powermode"] != nil }

    private var lowPowerOn: Bool {
        usesPowerMode ? values["powermode"] == 1 : values["lowpowermode"] == 1
    }

    private func setLowPower(_ on: Bool) {
        if usesPowerMode {
            // Don't touch High Power Mode when turning Low Power Mode "off".
            guard on || values["powermode"] == 1 else { return }
            set("powermode", on ? 1 : 0)
        } else {
            set("lowpowermode", on ? 1 : 0)
        }
    }

    @discardableResult
    private func pmset(_ args: String) -> Bool {
        let ok = Shell.runAdminReporting("/usr/bin/pmset \(scope.flag) \(args)")
        reload()
        return ok
    }

    private func set(_ key: String, _ value: Int) {
        pmset("\(key) \(value)")
    }

    private func commitDisplaySleep() {
        let minutes = displaySleepStops[Int(stopIndex)]
        guard minutes != (values["displaysleep"] ?? -1) else { return }
        let sleep = values["sleep"] ?? 0
        // The system can't sleep before the display does; keep "sleep" at or after "displaysleep".
        let ok: Bool
        if minutes != 0, sleep != 0, sleep < minutes {
            ok = pmset("displaysleep \(minutes) sleep \(minutes)")
        } else {
            ok = pmset("displaysleep \(minutes)")
        }
        // Cancelled or failed: put the slider back to what the system really has.
        if !ok { stopIndex = Double(indexForDisplaySleep(values["displaysleep"] ?? 0)) }
    }

    private static let previousSleepKey = "EnergySaver.previousSleep"

    private func setPreventSleep(_ prevent: Bool) {
        let current = values["sleep"] ?? 0
        if prevent {
            if current != 0 { UserDefaults.standard.set(current, forKey: Self.previousSleepKey + scope.flag) }
            set("sleep", 0)
        } else {
            let remembered = UserDefaults.standard.integer(forKey: Self.previousSleepKey + scope.flag)
            let display = values["displaysleep"] ?? 0
            set("sleep", remembered > 0 ? remembered : (display > 0 ? display : 10))
        }
    }
}

// MARK: - Schedule sheet

private struct ScheduleSheet: View {
    let initialText: String
    @Environment(\.dismiss) private var dismiss

    private static let dayOptions: [(String, String)] = [
        ("MTWRFSU", "Every Day"), ("MTWRF", "Weekdays"), ("SU", "Weekends"),
        ("M", "Monday"), ("T", "Tuesday"), ("W", "Wednesday"), ("R", "Thursday"),
        ("F", "Friday"), ("S", "Saturday"), ("U", "Sunday"),
    ]

    @State private var text = ""
    @State private var loaded = false
    @State private var wakeOn = false
    @State private var wakeDays = "MTWRF"
    @State private var wakeTime = Self.time(7, 0)
    @State private var sleepOn = false
    @State private var sleepKind = "sleep"
    @State private var sleepDays = "MTWRFSU"
    @State private var sleepTime = Self.time(22, 0)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Schedule").font(.headline)

            GroupBox("Current schedule") {
                ScrollView {
                    Text(loaded ? Self.readable(text) : "Reading…")
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(6)
                }
                .frame(height: 90)
            }

            VStack(alignment: .leading, spacing: 10) {
                row(isOn: $wakeOn, title: "Start up or wake", days: $wakeDays, time: $wakeTime)
                HStack(spacing: 8) {
                    Toggle("", isOn: $sleepOn).labelsHidden()
                    Picker("", selection: $sleepKind) {
                        Text("Sleep").tag("sleep")
                        Text("Shut Down").tag("shutdown")
                    }
                    .labelsHidden().fixedSize().disabled(!sleepOn)
                    Picker("", selection: $sleepDays) {
                        ForEach(Self.dayOptions, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    .labelsHidden().fixedSize().disabled(!sleepOn)
                    DatePicker("", selection: $sleepTime, displayedComponents: .hourAndMinute)
                        .labelsHidden().disabled(!sleepOn)
                }
            }

            NoteText("macOS supports one repeating start-up/wake event and one repeating sleep/shut-down event.")

            HStack {
                Button("Cancel Repeating Events") { cancelRepeat() }
                Spacer()
                Button("Cancel") { dismiss() }
                Button("OK") { apply() }.keyboardShortcut(.defaultAction).disabled(!wakeOn && !sleepOn)
                    .help("Turn on an event to schedule it, or use Cancel Repeating Events to remove the schedule.")
            }
        }
        .padding(20)
        .frame(width: 500)
        .onAppear {
            text = initialText
            loaded = true
            prefill(from: initialText)
        }
    }

    private func row(isOn: Binding<Bool>, title: String, days: Binding<String>, time: Binding<Date>) -> some View {
        HStack(spacing: 8) {
            Toggle(title, isOn: isOn)
                .frame(width: 130, alignment: .leading)
            Picker("", selection: days) {
                ForEach(Self.dayOptions, id: \.0) { Text($0.1).tag($0.0) }
            }
            .labelsHidden().fixedSize().disabled(!isOn.wrappedValue)
            DatePicker("", selection: time, displayedComponents: .hourAndMinute)
                .labelsHidden().disabled(!isOn.wrappedValue)
        }
    }

    private static func time(_ h: Int, _ m: Int) -> Date {
        Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: Date()) ?? Date()
    }

    private static func formatted(_ date: Date) -> String {
        let c = Calendar.current
        return String(format: "%02d:%02d:00", c.component(.hour, from: date), c.component(.minute, from: date))
    }

    /// Best-effort parse of the "Repeating power events:" block of `pmset -g sched`.
    private func prefill(from text: String) {
        guard let range = text.range(of: "Repeating power events:") else { return }
        let block = text[range.upperBound...].split(separator: "\n", omittingEmptySubsequences: true)
        for line in block {
            // The repeating events are indented; the next header ("Scheduled power events:") ends the block.
            guard line.first == " " || line.first == "\t", !line.hasSuffix(":") else { break }
            let l = line.lowercased()
            if l.contains("user-invisible") || l.trimmingCharacters(in: .whitespaces).hasPrefix("[") { continue }
            let isWake = l.contains("wake") || l.contains("poweron") || l.contains("power on")
            let isDown = l.contains("sleep") || l.contains("shutdown") || l.contains("shut down")
            guard isWake || isDown else { continue }
            let days = Self.parseDays(l)
            let date = Self.parseTime(l) ?? Self.time(isWake ? 7 : 22, 0)
            if isWake { wakeOn = true; wakeDays = days; wakeTime = date }
            else { sleepOn = true; sleepDays = days; sleepTime = date; sleepKind = l.contains("shut") ? "shutdown" : "sleep" }
        }
    }

    /// Day letters for a lowercased `pmset -g sched` line; falls back to every day when it isn't one of the choices.
    private static func parseDays(_ line: String) -> String {
        if line.contains("weekdays") { return "MTWRF" }
        if line.contains("weekends") { return "SU" }
        let names = [("monday", "M"), ("tuesday", "T"), ("wednesday", "W"), ("thursday", "R"),
                     ("friday", "F"), ("saturday", "S"), ("sunday", "U")]
        let found = names.filter { line.contains($0.0) }.map(\.1).joined()
        return dayOptions.contains { $0.0 == found } ? found : "MTWRFSU"
    }

    private static func parseTime(_ line: String) -> Date? {
        guard let match = line.range(of: #"\d{1,2}:\d{2}\s*(am|pm)?"#, options: .regularExpression) else { return nil }
        let raw = String(line[match]).replacingOccurrences(of: " ", with: "").uppercased()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["h:mma", "H:mm"] {
            formatter.dateFormat = format
            if let d = formatter.date(from: raw) {
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                return time(c.hour ?? 0, c.minute ?? 0)
            }
        }
        return nil
    }

    private func apply() {
        var args = ["repeat"]
        if wakeOn { args += ["wakeorpoweron", wakeDays, Self.formatted(wakeTime)] }
        if sleepOn { args += [sleepKind, sleepDays, Self.formatted(sleepTime)] }
        let command = "/usr/bin/pmset " + args.map(Shell.quote).joined(separator: " ")
        if Shell.runAdminReporting(command) { refreshText(); dismiss() }
    }

    private func cancelRepeat() {
        if Shell.runAdminReporting("/usr/bin/pmset repeat cancel") {
            wakeOn = false; sleepOn = false
            refreshText()
        }
    }

    /// Makes `pmset -g sched` readable: drops events macOS schedules for itself (calendar alarms, etc.)
    /// and the internal "by 'owner'" suffixes.
    static func readable(_ raw: String) -> String {
        let lines = raw.split(separator: "\n").map(String.init).filter { !$0.contains("user-invisible") }
        let cleaned = lines.map { line in
            line.replacingOccurrences(of: #" by '[^']*'"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"^\s*\[\d+\]\s*"#, with: "  ", options: .regularExpression)
        }
        let result = cleaned.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let meaningful = result.filter { !$0.hasSuffix(":") }
        return meaningful.isEmpty ? "No scheduled events." : result.joined(separator: "\n")
    }

    private func refreshText() {
        Task { text = await Shell.runAsync("/usr/bin/pmset", ["-g", "sched"]).out }
    }
}
