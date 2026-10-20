import SwiftUI

struct LanguageRegionPane: View {
    @State private var languages: [String] = []
    @State private var selection: String?
    @State private var showAdd = false

    @State private var localeID = "en_US"
    @State private var firstWeekday: Int?
    @State private var temperature: String?
    @State private var units: String?
    @State private var force24 = false
    @State private var loaded = false

    private static let weekdays: [(Int?, String)] = [
        (nil, "Automatic"), (1, "Sunday"), (2, "Monday"), (3, "Tuesday"), (4, "Wednesday"),
        (5, "Thursday"), (6, "Friday"), (7, "Saturday"),
    ]

    private static let calendars: [(String?, String)] = [
        (nil, "Automatic"), ("gregorian", "Gregorian"), ("iso8601", "ISO 8601"), ("buddhist", "Buddhist"),
        ("chinese", "Chinese"), ("hebrew", "Hebrew"), ("islamic", "Islamic"), ("japanese", "Japanese"),
        ("persian", "Persian"), ("roc", "Republic of China"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PrefBox("Preferred languages") {
                HStack(alignment: .top, spacing: 10) {
                    List(selection: $selection) {
                        ForEach(languages, id: \.self) { code in
                            HStack {
                                Text(Self.languageName(code))
                                Spacer()
                                Text(code).font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                            .tag(code)
                        }
                    }
                    .frame(height: 64)
                    .border(Color.primary.opacity(0.2))

                    VStack(spacing: 6) {
                        Button("Add…") { showAdd = true }
                            .searchTarget("language.add-language")
                        Button("Remove") { remove() }
                            .disabled(selection == nil || languages.count < 2)
                            .searchTarget("language.remove-language")
                        Button("Move Up") { move(-1) }
                            .disabled(selectedIndex == nil || selectedIndex == 0)
                            .searchTarget("language.reorder-languages")
                        Button("Move Down") { move(1) }
                            .disabled(selectedIndex == nil || selectedIndex == languages.count - 1)
                    }
                    .controlSize(.small)
                    .frame(width: 90)
                }
                NoteText("The first language is used for menus and dialogs. Language changes take effect after you log out and back in.")
            }
            .searchTarget("language.preferred-languages")

            PrefForm {
                Picker("Region:", selection: Binding(get: { region }, set: setRegion)) {
                    ForEach(Self.regions, id: \.0) { Text($0.1).tag($0.0) }
                }
                .fixedSize()
                .searchTarget("language.region")

                Picker("Calendar:", selection: Binding(get: { calendarID }, set: setCalendar)) {
                    ForEach(Self.calendars, id: \.0) { Text($0.1).tag($0.0) }
                }
                .fixedSize()
                .searchTarget("language.calendar")

                Picker("First day of week:", selection: Binding(get: { firstWeekday }, set: setWeekday)) {
                    ForEach(Self.weekdays, id: \.0) { Text($0.1).tag($0.0) }
                }
                .fixedSize()
                .searchTarget("language.first-day-of-week")

                Picker("Temperature:", selection: Binding(get: { temperature }, set: setTemperature)) {
                    Text("Automatic").tag(String?.none)
                    Text("Celsius (°C)").tag(String?.some("Celsius"))
                    Text("Fahrenheit (°F)").tag(String?.some("Fahrenheit"))
                }
                .fixedSize()
                .searchTarget("language.temperature")

                Picker("Measurement units:", selection: Binding(get: { units }, set: setUnits)) {
                    Text("Automatic").tag(String?.none)
                    Text("Metric").tag(String?.some("Metric"))
                    Text("U.S.").tag(String?.some("US"))
                }
                .fixedSize()
                .searchTarget("language.measurement-units")

                Toggle("24-hour time", isOn: Binding(get: { force24 }, set: setForce24))
                    .searchTarget("language.24-hour-time")

                Divider()

                PrefRow("Format preview:") { preview }
                    .searchTarget("language.format-preview")
            }

            NoteText("Region, calendar, unit and time format changes apply to apps when they are next opened.")
        }
        .sheet(isPresented: $showAdd) {
            AddLanguageSheet(existing: languages) { code in
                languages.append(code)
                saveLanguages()
            }
        }
        .onAppear(perform: load)
    }

    // MARK: Preview

    private var previewLocale: Locale { Locale(identifier: localeID) }

    private var preview: some View {
        let locale = previewLocale
        let now = Date()
        let dateFormatter = DateFormatter()
        dateFormatter.locale = locale
        dateFormatter.dateStyle = .full
        dateFormatter.timeStyle = .none
        let timeFormatter = DateFormatter()
        timeFormatter.locale = locale
        timeFormatter.setLocalizedDateFormatFromTemplate(force24 ? "Hmmss" : "hmmss")
        let number = NumberFormatter()
        number.locale = locale
        number.numberStyle = .decimal
        let currency = NumberFormatter()
        currency.locale = locale
        currency.numberStyle = .currency
        return VStack(alignment: .leading, spacing: 3) {
            Text(dateFormatter.string(from: now))
            Text(timeFormatter.string(from: now))
            Text("\(number.string(from: 1234567.89) ?? "")    \(currency.string(from: 12345.67) ?? "")")
        }
        .font(.system(size: 12))
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    private static func localeUses24Hour(_ locale: Locale) -> Bool {
        let format = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? ""
        return !format.contains("a")
    }

    // MARK: Locale keywords (AppleLocale looks like "en_US@rg=dezzzz")

    private var baseLocale: String { localeID.split(separator: "@", maxSplits: 1).first.map(String.init) ?? localeID }

    private var keywords: [(String, String)] {
        guard let at = localeID.firstIndex(of: "@") else { return [] }
        return localeID[localeID.index(after: at)...].split(separator: ";").compactMap { part in
            let pair = part.split(separator: "=", maxSplits: 1)
            return pair.count == 2 ? (String(pair[0]), String(pair[1])) : nil
        }
    }

    private func keyword(_ name: String) -> String? { keywords.first { $0.0 == name }?.1 }

    private func settingKeyword(_ name: String, to value: String?) {
        var list = keywords.filter { $0.0 != name }
        if let value { list.append((name, value)) }
        let tail = list.map { "\($0.0)=\($0.1)" }.joined(separator: ";")
        localeID = tail.isEmpty ? baseLocale : baseLocale + "@" + tail
        Prefs.set("AppleLocale", localeID, domain: Prefs.global)
    }

    private var region: String {
        if let rg = keyword("rg"), rg.count >= 2 { return String(rg.prefix(2)).uppercased() }
        return previewLocale.region?.identifier ?? "US"
    }

    private var calendarID: String? { keyword("calendar") }

    private static let regions: [(String, String)] = {
        let english = Locale(identifier: "en_US")
        return Locale.Region.isoRegions
            .filter { $0.identifier.count == 2 }
            .compactMap { r in english.localizedString(forRegionCode: r.identifier).map { (r.identifier, $0) } }
            .sorted { $0.1.localizedCaseInsensitiveCompare($1.1) == .orderedAscending }
    }()

    private func setRegion(_ code: String) {
        settingKeyword("rg", to: code.lowercased() + "zzzz")
    }

    private func setCalendar(_ id: String?) {
        settingKeyword("calendar", to: id)
        firstWeekday = storedWeekday()
    }

    // MARK: Other settings

    private func setWeekday(_ day: Int?) {
        firstWeekday = day
        var dict = (Prefs.value("AppleFirstWeekday", domain: Prefs.global) as? [String: Any]) ?? [:]
        let key = calendarID ?? "gregorian"
        if let day { dict[key] = day } else { dict.removeValue(forKey: key) }
        Prefs.set("AppleFirstWeekday", dict.isEmpty ? nil : dict, domain: Prefs.global)
    }

    /// The first weekday stored for the currently selected calendar, if any.
    private func storedWeekday() -> Int? {
        let dict = Prefs.value("AppleFirstWeekday", domain: Prefs.global) as? [String: Any]
        return (dict?[calendarID ?? "gregorian"] as? NSNumber)?.intValue
    }

    private func setTemperature(_ unit: String?) {
        temperature = unit
        Prefs.set("AppleTemperatureUnit", unit, domain: Prefs.global)
    }

    private func setUnits(_ value: String?) {
        units = value
        switch value {
        case "Metric":
            Prefs.set("AppleMeasurementUnits", "Centimeters", domain: Prefs.global)
            Prefs.set("AppleMetricUnits", true, domain: Prefs.global)
        case "US":
            Prefs.set("AppleMeasurementUnits", "Inches", domain: Prefs.global)
            Prefs.set("AppleMetricUnits", false, domain: Prefs.global)
        default:
            Prefs.remove("AppleMeasurementUnits", domain: Prefs.global)
            Prefs.remove("AppleMetricUnits", domain: Prefs.global)
        }
    }

    private func setForce24(_ on: Bool) {
        force24 = on
        Prefs.set("AppleICUForce24HourTime", on ? true : nil, domain: Prefs.global)
        Prefs.set("AppleICUForce12HourTime", on ? nil : true, domain: Prefs.global)
    }

    // MARK: Languages

    private var selectedIndex: Int? { selection.flatMap { languages.firstIndex(of: $0) } }

    private func move(_ offset: Int) {
        guard let index = selectedIndex, languages.indices.contains(index + offset) else { return }
        languages.swapAt(index, index + offset)
        saveLanguages()
    }

    private func remove() {
        guard let index = selectedIndex, languages.count > 1 else { return }
        languages.remove(at: index)
        selection = nil
        saveLanguages()
    }

    private func saveLanguages() {
        Prefs.set("AppleLanguages", languages, domain: Prefs.global)
    }

    static func languageName(_ code: String) -> String {
        let english = Locale(identifier: "en_US")
        return english.localizedString(forIdentifier: code.replacingOccurrences(of: "-", with: "_")) ?? code
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        languages = (Prefs.value("AppleLanguages", domain: Prefs.global) as? [String]) ?? Locale.preferredLanguages
        localeID = (Prefs.value("AppleLocale", domain: Prefs.global) as? String) ?? Locale.current.identifier
        temperature = Prefs.value("AppleTemperatureUnit", domain: Prefs.global) as? String
        if let unit = Prefs.value("AppleMeasurementUnits", domain: Prefs.global) as? String {
            units = unit == "Inches" ? "US" : "Metric"
        }
        firstWeekday = storedWeekday()
        if Prefs.value("AppleICUForce24HourTime", domain: Prefs.global) != nil {
            force24 = Prefs.bool("AppleICUForce24HourTime", domain: Prefs.global)
        } else if Prefs.value("AppleICUForce12HourTime", domain: Prefs.global) != nil,
                  Prefs.bool("AppleICUForce12HourTime", domain: Prefs.global) {
            force24 = false
        } else {
            force24 = Self.localeUses24Hour(previewLocale)
        }
    }
}

// MARK: - Add language sheet

private struct AddLanguageSheet: View {
    let existing: [String]
    let onAdd: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var choice: String?

    private static let all: [(String, String)] = {
        let english = Locale(identifier: "en_US")
        var codes = Set<String>()
        for id in Locale.availableIdentifiers where !id.contains("@") && !id.contains("POSIX") {
            codes.insert(id.replacingOccurrences(of: "_", with: "-"))
        }
        return codes.compactMap { code in
            english.localizedString(forIdentifier: code.replacingOccurrences(of: "-", with: "_")).map { (code, $0) }
        }
        .sorted { $0.1.localizedCaseInsensitiveCompare($1.1) == .orderedAscending }
    }()

    private var filtered: [(String, String)] {
        Self.all.filter { item in
            !existing.contains(item.0)
                && (search.isEmpty || item.1.localizedCaseInsensitiveContains(search)
                    || item.0.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose a language to add:")
            TextField("Search", text: $search).textFieldStyle(.roundedBorder)
            List(selection: $choice) {
                ForEach(filtered, id: \.0) { item in
                    HStack {
                        Text(item.1)
                        Spacer()
                        Text(item.0).foregroundStyle(.secondary).font(.system(size: 11))
                    }
                    .tag(item.0)
                }
            }
            .frame(height: 260)
            .border(Color.primary.opacity(0.2))
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Add") {
                    if let choice { onAdd(choice) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(choice == nil)
            }
        }
        .padding(20)
        .frame(width: 440)
    }
}
