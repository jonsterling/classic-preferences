import SwiftUI

// MARK: - Model

private struct PrinterEntry: Identifiable, Hashable {
    let name: String
    var title: String
    var status: String
    var isDisabled: Bool
    var location: String
    var kind: String
    var deviceURI: String
    var isShared: Bool
    var isAcceptingJobs: Bool

    var id: String { name }

    var connection: String {
        guard let url = URL(string: deviceURI), let scheme = url.scheme else { return deviceURI }
        switch scheme {
        case "usb": return "USB"
        case "dnssd", "ipp", "ipps": return "Network (AirPrint / IPP)"
        case "lpd": return "Network (LPD)"
        case "socket": return "Network (JetDirect)"
        default: return scheme
        }
    }
}

private struct PrinterSnapshot {
    var printers: [PrinterEntry] = []
    var defaultName: String?
    var cupsMissing = false
}

private enum CUPS {
    static let lpstat = "/usr/bin/lpstat"
    static let lpoptions = "/usr/bin/lpoptions"

    /// Splits `key=value key='quoted value'` output of `lpoptions -p`.
    static func parseOptions(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        var key = "", value = ""
        var inKey = true, quoted = false, escaped = false
        func flush() {
            if !key.isEmpty { result[key] = value }
            key = ""; value = ""; inKey = true; quoted = false
        }
        for ch in text {
            if escaped { value.append(ch); escaped = false; continue }
            if ch == "\\" { escaped = true; continue }
            if quoted {
                if ch == "'" { quoted = false } else { value.append(ch) }
            } else if ch == "'" {
                quoted = true
            } else if ch == " " || ch == "\n" {
                flush()
            } else if ch == "=" && inKey {
                inKey = false
            } else if inKey {
                key.append(ch)
            } else {
                value.append(ch)
            }
        }
        flush()
        return result
    }

    static func load() async -> PrinterSnapshot {
        guard FileManager.default.isExecutableFile(atPath: lpstat) else {
            return PrinterSnapshot(cupsMissing: true)
        }
        let list = await Shell.runAsync(lpstat, ["-p"])
        let def = await Shell.runAsync(lpstat, ["-d"])
        var snapshot = PrinterSnapshot()
        if def.ok, let range = def.out.range(of: "destination:") {
            let name = def.out[range.upperBound...].trimmingCharacters(in: .whitespaces)
            if !name.isEmpty { snapshot.defaultName = name }
        }
        for line in list.lines where line.hasPrefix("printer ") {
            let rest = line.dropFirst("printer ".count)
            guard let name = rest.split(separator: " ").first.map(String.init) else { continue }
            let tail = rest.dropFirst(name.count)
            let disabled = tail.contains("disabled")
            let printing = tail.contains("now printing")
            let options = parseOptions(await Shell.runAsync(lpoptions, ["-p", name]).out)
            snapshot.printers.append(PrinterEntry(
                name: name,
                title: name.replacingOccurrences(of: "_", with: " "),
                status: disabled ? "Paused" : (printing ? "Printing" : "Idle"),
                isDisabled: disabled,
                location: options["printer-location"] ?? "",
                kind: options["printer-make-and-model"] ?? "",
                deviceURI: options["device-uri"] ?? "",
                isShared: options["printer-is-shared"] == "true",
                isAcceptingJobs: options["printer-is-accepting-jobs"] != "false"))
        }
        return snapshot
    }

    /// Choices for PageSize and the current default, from `lpoptions -p NAME -l`.
    static func pageSizes(for name: String) async -> (choices: [String], current: String?) {
        let out = await Shell.runAsync(lpoptions, ["-p", name, "-l"]).out
        for line in out.split(separator: "\n") where line.hasPrefix("PageSize/") {
            guard let colon = line.firstIndex(of: ":") else { continue }
            var choices: [String] = [], current: String?
            for token in line[line.index(after: colon)...].split(separator: " ") {
                var t = String(token)
                if t.hasPrefix("*") { t.removeFirst(); current = t }
                if t.hasPrefix("Custom.") { continue }
                choices.append(t)
            }
            return (choices, current)
        }
        return ([], nil)
    }
}

// MARK: - Pane

struct PrintersPane: View {
    @State private var snapshot: PrinterSnapshot?
    @State private var selection: String?
    @State private var confirmRemove = false
    @State private var busy = false
    @State private var paperChoices: [String] = []
    @State private var paperCurrent: String?

    var body: some View {
        Group {
            if let snapshot {
                content(snapshot)
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 80)
            }
        }
        .task { await reload() }
        .task(id: selection) {
            guard let selection else { paperChoices = []; return }
            let result = await CUPS.pageSizes(for: selection)
            paperChoices = result.choices
            paperCurrent = result.current
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await reload() }
        }
    }

    @ViewBuilder
    private func content(_ snapshot: PrinterSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 0) {
                    List(snapshot.printers, selection: $selection) { printer in
                        HStack(spacing: 8) {
                            Image(systemName: "printer.fill").font(.system(size: 20)).frame(width: 26)
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(printer.title).lineLimit(1)
                                Text(printer.name == snapshot.defaultName ? "\(printer.status) – Default" : printer.status)
                                    .font(.system(size: 10)).foregroundStyle(.secondary)
                            }
                        }
                        .tag(printer.id)
                    }
                    .frame(width: 230, height: 220)
                    .overlay {
                        if snapshot.printers.isEmpty { emptyState(snapshot) }
                    }
                    .searchTarget("printers.printer-list")

                    HStack(spacing: 0) {
                        Button { addPrinter() } label: { Image(systemName: "plus").frame(width: 26, height: 20) }
                            .searchTarget("printers.add-printer")
                        Button { confirmRemove = true } label: { Image(systemName: "minus").frame(width: 26, height: 20) }
                            .disabled(selected(snapshot) == nil || busy)
                            .searchTarget("printers.remove-printer")
                        Spacer()
                    }
                    .buttonStyle(.borderless)
                    .padding(4)
                    .frame(width: 230)
                }

                if let printer = selected(snapshot) {
                    detail(printer, snapshot)
                } else {
                    Text(snapshot.printers.isEmpty ? "" : "Select a printer")
                        .foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 200)
                }
            }

            Divider()

            if !snapshot.printers.isEmpty {
                PrefForm {
                    Picker("Default printer:", selection: Binding(
                        get: { snapshot.defaultName ?? "" }, set: setDefault)) {
                        if snapshot.defaultName == nil { Text("None").tag("") }
                        ForEach(snapshot.printers) { Text($0.title).tag($0.name) }
                    }
                    .fixedSize()
                    .searchTarget("printers.default-printer")
                    if !paperChoices.isEmpty, let printer = selected(snapshot) {
                        Picker("Paper size for “\(printer.title)”:", selection: Binding(
                            get: { paperCurrent ?? "" }, set: { setPaper(printer, $0) })) {
                            ForEach(paperChoices, id: \.self) { Text(Self.paperNames[$0] ?? $0).tag($0) }
                        }
                        .fixedSize()
                        .searchTarget("printers.default-paper-size")
                    }
                }
            }
        }
        .confirmationDialog("Are you sure you want to delete the printer “\(selected(snapshot)?.title ?? "")”?",
                            isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Delete Printer", role: .destructive) { removeSelected() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the printer for all users and asks for an administrator password.")
        }
    }

    private func emptyState(_ snapshot: PrinterSnapshot) -> some View {
        VStack(spacing: 6) {
            Image(systemName: "printer").font(.system(size: 28)).foregroundStyle(.tertiary)
            Text(snapshot.cupsMissing ? "Printing service unavailable" : "No printers")
                .font(.system(size: 12, weight: .medium))
            Text(snapshot.cupsMissing ? "CUPS could not be found on this Mac." : "Click + to add a printer.")
                .font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(12)
    }

    private func detail(_ printer: PrinterEntry, _ snapshot: PrinterSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "printer.fill").font(.system(size: 40)).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(printer.title).font(.title3.weight(.semibold))
                    StatusDot(!printer.isDisabled && printer.isAcceptingJobs,
                              printer.isDisabled ? "Paused" : (printer.isAcceptingJobs ? printer.status : "Not accepting jobs"))
                        .font(.system(size: 11))
                }
            }

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 8, verticalSpacing: 5) {
                infoRow("Location:", printer.location.isEmpty ? "–" : printer.location)
                infoRow("Kind:", printer.kind.isEmpty ? "–" : printer.kind)
                infoRow("Connection:", printer.connection.isEmpty ? "–" : printer.connection)
                infoRow("Queue name:", printer.name)
            }
            .searchTarget("printers.printer-info")

            Button("Open Print Center…") { openQueue() }
                .searchTarget("printers.open-print-queue")

            Toggle("Share this printer on the network", isOn: Binding(
                get: { printer.isShared }, set: { setShared(printer, $0) }))
                .disabled(busy)
                .searchTarget("printers.share-printer")
            NoteText("Changing sharing requires an administrator password. Printer Sharing must also be turned on in Sharing settings for other computers to see this printer.")
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
            Text(value).textSelection(.enabled).lineLimit(2)
        }
        .font(.system(size: 12))
    }

    // MARK: Actions

    private func selected(_ snapshot: PrinterSnapshot) -> PrinterEntry? {
        snapshot.printers.first { $0.name == selection }
    }

    private func reload() async {
        let loaded = await CUPS.load()
        snapshot = loaded
        if selection == nil || !loaded.printers.contains(where: { $0.name == selection }) {
            selection = loaded.defaultName.flatMap { d in loaded.printers.first { $0.name == d }?.name }
                ?? loaded.printers.first?.name
        }
    }

    private func addPrinter() {
        let url = URL(fileURLWithPath: "/System/Library/CoreServices/AddPrinter.app")
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.open(url)
        } else {
            DeepLink.open("com.apple.Print-Scan-Settings.extension")
        }
    }

    private func openQueue() {
        for path in ["/System/Applications/Utilities/Print Center.app", "/System/Library/CoreServices/Print Center.app"]
        where FileManager.default.fileExists(atPath: path) {
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
            return
        }
        DeepLink.open("com.apple.Print-Scan-Settings.extension")
    }

    private func setDefault(_ name: String) {
        guard !name.isEmpty else { return }
        Task {
            let result = await Shell.runAsync(CUPS.lpoptions, ["-d", name])
            if !result.ok { AppModel.shared.showError("Couldn’t set the default printer:\n\(result.err)") }
            await reload()
        }
    }

    private func setShared(_ printer: PrinterEntry, _ shared: Bool) {
        busy = true
        let ok = Shell.runAdminReporting("/usr/sbin/lpadmin -p " + Shell.quote(printer.name)
                                         + " -o printer-is-shared=" + (shared ? "true" : "false"))
        _ = ok
        Task {
            await reload()
            busy = false
        }
    }

    private static let paperNames: [String: String] = [
        "Letter": "US Letter", "Legal": "US Legal", "Executive": "Executive", "A4": "A4", "A5": "A5", "A6": "A6",
        "ISOB5": "ISO B5", "ISOB6": "ISO B6", "B5": "JIS B5", "Env10": "Envelope #10", "EnvDL": "Envelope DL",
        "EnvC5": "Envelope C5", "EnvMonarch": "Envelope Monarch", "Postcard": "Postcard",
    ]

    private func setPaper(_ printer: PrinterEntry, _ value: String) {
        paperCurrent = value
        Task {
            let result = await Shell.runAsync(CUPS.lpoptions, ["-p", printer.name, "-o", "PageSize=" + value])
            if !result.ok { AppModel.shared.showError("Couldn’t set the paper size:\n\(result.err)") }
        }
    }

    private func removeSelected() {
        guard let snapshot, let printer = selected(snapshot) else { return }
        busy = true
        let ok = Shell.runAdminReporting("/usr/sbin/lpadmin -x " + Shell.quote(printer.name))
        Task {
            if ok { selection = nil }
            await reload()
            busy = false
        }
    }
}
