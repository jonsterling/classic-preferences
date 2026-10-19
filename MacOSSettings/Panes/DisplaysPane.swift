import SwiftUI
import CoreGraphics

// MARK: - Model helpers

fileprivate struct DisplayInfo: Identifiable, Hashable {
    let id: CGDirectDisplayID
    let name: String
}

fileprivate struct ModeInfo: Identifiable {
    let mode: CGDisplayMode
    var id: Int32 { mode.ioDisplayModeID }
    var width: Int { mode.width }
    var height: Int { mode.height }
    var pixelWidth: Int { mode.pixelWidth }
    var pixelHeight: Int { mode.pixelHeight }
    var refresh: Double { mode.refreshRate }
    var isHiDPI: Bool { mode.pixelWidth > mode.width }
    var isDefault: Bool { mode.ioFlags & 0x4 != 0 }
    var rateKey: Int { Int(refresh.rounded()) }
    var sizeKey: String { "\(width)x\(height)x\(pixelWidth)" }

    var title: String { "\(width) × \(height)" }
}

fileprivate enum DisplayHelper {
    static func activeDisplays() -> [DisplayInfo] {
        NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            return DisplayInfo(id: CGDirectDisplayID(number.uint32Value), name: screen.localizedName)
        }
    }

    static func onlineDisplays() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        guard count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)
        return Array(ids.prefix(Int(count)))
    }

    static func name(of id: CGDirectDisplayID) -> String {
        if let info = activeDisplays().first(where: { $0.id == id }) { return info.name }
        return CGDisplayIsBuiltin(id) != 0 ? "Built-in Display" : "Display \(id)"
    }

    static func modes(of id: CGDirectDisplayID) -> [ModeInfo] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
        guard let all = CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] else { return [] }
        return all.filter { $0.isUsableForDesktopGUI() }.map(ModeInfo.init)
    }

    /// Applies a display mode permanently. Returns an error message on failure.
    static func apply(_ mode: CGDisplayMode, to id: CGDirectDisplayID) -> String? {
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else {
            return "Could not begin the display configuration."
        }
        let configured = CGConfigureDisplayWithDisplayMode(config, id, mode, nil)
        guard configured == .success else {
            CGCancelDisplayConfiguration(config)
            return "The display does not accept this mode (error \(configured.rawValue))."
        }
        let result = CGCompleteDisplayConfiguration(config, .permanently)
        return result == .success ? nil : "The display configuration failed (error \(result.rawValue))."
    }
}

// MARK: - Pane

struct DisplaysPane: View {
    @State private var displays = DisplayHelper.activeDisplays()
    @State private var online = DisplayHelper.onlineDisplays()
    @State private var selected: CGDirectDisplayID = CGMainDisplayID()

    var body: some View {
        PrefTabView {
            VStack(alignment: .leading, spacing: 8) {
                if displays.count > 1 {
                    PrefForm {
                        Picker("Display:", selection: Binding(get: { effectiveID }, set: { selected = $0 })) {
                            ForEach(displays) { Text($0.name).tag($0.id) }
                        }
                        .fixedSize()
                        .searchTarget("displays.display-picker")
                    }
                }
                DisplayTab(displayID: effectiveID)
                    .id(effectiveID)
            }
            .prefTab("Display")
            NightShiftTab()
                .prefTab("Night Shift")
            if online.count > 1 {
                ArrangementTab(onChange: reload)
                    .prefTab("Arrangement")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            reload()
        }
        .onAppear {
            if !displays.contains(where: { $0.id == selected }), let first = displays.first { selected = first.id }
        }
    }

    private var effectiveID: CGDirectDisplayID {
        displays.contains(where: { $0.id == selected }) ? selected : (displays.first?.id ?? CGMainDisplayID())
    }

    private func reload() {
        displays = DisplayHelper.activeDisplays()
        online = DisplayHelper.onlineDisplays()
    }
}

// MARK: - Display tab

private struct DisplayTab: View {
    let displayID: CGDirectDisplayID

    @State private var modes: [ModeInfo] = []
    @State private var currentID: Int32?
    @State private var scaled = false
    @State private var brightness: Double = 0
    @State private var hasBrightness = false
    @State private var rate: Int = 0

    private var current: ModeInfo? { modes.first { $0.id == currentID } }
    private var defaultMode: ModeInfo? { modes.first { $0.isDefault } }

    /// Refresh rates offered for the current resolution.
    private var rates: [Int] {
        guard let current else { return [] }
        let same = modes.filter { $0.sizeKey == current.sizeKey && $0.rateKey > 0 }
        return Array(Set(same.map(\.rateKey))).sorted(by: >)
    }

    /// One entry per "looks like" size at the current refresh rate.
    private var scaledModes: [ModeInfo] {
        let hiDPI = modes.contains(where: \.isHiDPI) ? modes.filter(\.isHiDPI) : modes
        let wanted = current?.rateKey ?? 0
        let atRate = hiDPI.filter { $0.rateKey == wanted }
        var seen = Set<String>()
        return (atRate.isEmpty ? hiDPI : atRate)
            .sorted { ($0.width, $0.height) < ($1.width, $1.height) }
            .filter { seen.insert($0.sizeKey).inserted }
    }

    var body: some View {
        PrefForm {
            LabeledContent("Resolution:") {
                VStack(alignment: .leading, spacing: 8) {
                    Picker("", selection: Binding(get: { scaled }, set: setScaled)) {
                        Text(defaultLabel).tag(false)
                        Text("Scaled").tag(true)
                    }
                    .pickerStyle(.radioGroup)
                    .labelsHidden()
                    .searchTarget("displays.scaled-resolution")

                    if scaled {
                        ScrollViewReader { proxy in
                            List(scaledModes, selection: Binding(get: { currentID }, set: select)) { info in
                                HStack {
                                    Text(info.isHiDPI ? "Looks like \(info.title)" : info.title)
                                    Spacer()
                                    if info.isDefault { Text("Default").foregroundStyle(.secondary).font(.system(size: 11)) }
                                }
                                .tag(info.id)
                                .id(info.id)
                            }
                            .listStyle(.bordered(alternatesRowBackgrounds: true))
                            .frame(width: 300, height: 150)
                            .onAppear {
                                if let id = currentID { DispatchQueue.main.async { proxy.scrollTo(id, anchor: .center) } }
                            }
                        }
                        if let current {
                            NoteText("Current: \(current.title)" + (current.isHiDPI ? " (\(current.pixelWidth) × \(current.pixelHeight) pixels)" : ""))
                        }
                    }
                }
            }
            .searchTarget("displays.resolution")

            if rates.count > 1, let current {
                Picker("Refresh Rate:", selection: Binding(get: { current.rateKey }, set: setRate)) {
                    ForEach(rates, id: \.self) { Text("\($0) Hertz").tag($0) }
                }
                .fixedSize()
                .searchTarget("displays.refresh-rate")
            }

            if hasBrightness {
                Divider()
                LabeledSlider(title: "Brightness:", value: $brightness, range: 0...1,
                              minLabel: "Dim", maxLabel: "Bright",
                              onLiveChange: { PrivateAPI.setBrightness(Float($0), of: displayID) })
                    .searchTarget("displays.brightness")
            }
        }
        .padding(.top, 8)
        .onAppear(perform: load)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            refreshCurrent()
        }
    }

    private var defaultLabel: String {
        if let defaultMode { return "Default for display" + (defaultMode.isHiDPI ? "" : "") }
        return "Default for display"
    }

    private func load() {
        modes = DisplayHelper.modes(of: displayID)
        refreshCurrent()
        if let value = PrivateAPI.brightness(of: displayID) {
            brightness = Double(value)
            hasBrightness = true
        } else {
            hasBrightness = false
        }
        scaled = !(current?.isDefault ?? true)
    }

    private func refreshCurrent() {
        currentID = CGDisplayCopyDisplayMode(displayID)?.ioDisplayModeID
    }

    private func setScaled(_ value: Bool) {
        scaled = value
        if !value, let defaultMode, defaultMode.id != currentID { apply(defaultMode) }
    }

    private func select(_ id: Int32?) {
        guard let id, id != currentID, let info = modes.first(where: { $0.id == id }) else { return }
        apply(info)
    }

    private func setRate(_ newRate: Int) {
        guard let current else { return }
        let candidates = modes.filter { $0.sizeKey == current.sizeKey && $0.rateKey == newRate }
        guard let best = candidates.min(by: { abs($0.refresh - Double(newRate)) < abs($1.refresh - Double(newRate)) }) else { return }
        apply(best)
    }

    private func apply(_ info: ModeInfo) {
        if let error = DisplayHelper.apply(info.mode, to: displayID) {
            AppModel.shared.showError(error)
        }
        currentID = info.id
        // Give the display a moment to settle, then re-read the real state.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            refreshCurrent()
            modes = DisplayHelper.modes(of: displayID)
        }
    }
}

// MARK: - Night Shift tab

private struct NightShiftTab: View {
    @State private var mode: NightShift.Mode = .off
    @State private var active = false
    @State private var strength: Double = 0.5
    @State private var from = Date()
    @State private var to = Date()
    @State private var available = false
    @State private var loaded = false

    var body: some View {
        Group {
            if available {
                PrefForm {
                    Picker("Schedule:", selection: Binding(get: { mode }, set: setMode)) {
                        Text("Off").tag(NightShift.Mode.off)
                        Text("Custom").tag(NightShift.Mode.custom)
                        Text("Sunset to Sunrise").tag(NightShift.Mode.sunsetToSunrise)
                    }
                    .fixedSize()
                    .searchTarget("displays.night-shift-schedule")
                    .searchTarget("displays.night-shift-custom-times", bookmarkable: false)

                    if mode == .custom {
                        PrefRow("From:") {
                            DatePicker("", selection: Binding(get: { from }, set: { from = $0; commitSchedule() }),
                                       displayedComponents: .hourAndMinute)
                                .labelsHidden()
                        }
                        PrefRow("To:") {
                            DatePicker("", selection: Binding(get: { to }, set: { to = $0; commitSchedule() }),
                                       displayedComponents: .hourAndMinute)
                                .labelsHidden()
                        }
                    }

                    Toggle("Manual: Turn On Until Tomorrow", isOn: Binding(get: { active }, set: setActive))
                        .searchTarget("displays.night-shift-manual")

                    Divider()

                    LabeledSlider(title: "Color temperature:", value: $strength, range: 0...1,
                                  minLabel: "Less Warm", maxLabel: "More Warm",
                                  onLiveChange: { NightShift.shared.setStrength(Float($0)) })
                        .searchTarget("displays.night-shift-color-temperature")
                }
                .padding(.top, 8)
            } else {
                VStack(spacing: 12) {
                    UnsupportedBanner("Night Shift is not available on this Mac or display configuration.")
                    SystemSettingsLink(title: "Night Shift", paneID: "com.apple.Displays-Settings.extension")
                }
                .padding(.top, 8)
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard NightShift.shared.isAvailable, let status = NightShift.shared.status else { return }
        available = true
        mode = status.mode
        active = status.active
        strength = Double(NightShift.shared.strength ?? 0.5)
        from = Self.date(status.fromHour, status.fromMinute, fallback: (22, 0))
        to = Self.date(status.toHour, status.toMinute, fallback: (7, 0))
    }

    private static func date(_ h: Int32, _ m: Int32, fallback: (Int, Int)) -> Date {
        let hour = (h == 0 && m == 0) ? fallback.0 : Int(h)
        let minute = (h == 0 && m == 0) ? fallback.1 : Int(m)
        return Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
    }

    private func setMode(_ newMode: NightShift.Mode) {
        mode = newMode
        NightShift.shared.setMode(newMode)
        if newMode == .custom { commitSchedule() }
        refreshActive()
    }

    private func commitSchedule() {
        let c = Calendar.current
        NightShift.shared.setSchedule(fromHour: Int32(c.component(.hour, from: from)), fromMinute: Int32(c.component(.minute, from: from)),
                                      toHour: Int32(c.component(.hour, from: to)), toMinute: Int32(c.component(.minute, from: to)))
    }

    private func setActive(_ on: Bool) {
        active = on
        NightShift.shared.setActive(on)
        refreshActive()
    }

    private func refreshActive() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            if let status = NightShift.shared.status { active = status.active }
        }
    }
}

// MARK: - Arrangement tab

private struct ArrangementTab: View {
    var onChange: () -> Void
    @State private var ids = DisplayHelper.onlineDisplays()
    @State private var mirrored = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("To rearrange the displays, drag them to the desired position. To relocate the menu bar, drag it to a different display.")
                .font(.system(size: 12))
                .fixedSize(horizontal: false, vertical: true)

            ArrangementDiagram(ids: ids)
                .frame(maxWidth: .infinity)
                .frame(height: 170)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.05)))

            HStack {
                Toggle("Mirror Displays", isOn: Binding(get: { mirrored }, set: setMirror))
                    .searchTarget("displays.mirror-displays")
                Spacer()
                Button("Arrange in System Settings…") { DeepLink.open("com.apple.Displays-Settings.extension") }
                    .controlSize(.small)
                    .searchTarget("displays.rearrange-displays")
            }
        }
        .padding(.top, 8)
        .onAppear(perform: load)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in load() }
    }

    private func load() {
        ids = DisplayHelper.onlineDisplays()
        mirrored = ids.contains { CGDisplayIsInMirrorSet($0) != 0 }
    }

    private func setMirror(_ on: Bool) {
        mirrored = on
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else {
            AppModel.shared.showError("Could not begin the display configuration.")
            return
        }
        let main = CGMainDisplayID()
        for id in ids where id != main {
            CGConfigureDisplayMirrorOfDisplay(config, id, on ? main : kCGNullDirectDisplay)
        }
        if CGCompleteDisplayConfiguration(config, .permanently) != .success {
            CGCancelDisplayConfiguration(config)
            AppModel.shared.showError("The display configuration failed.")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { load(); onChange() }
    }
}

private struct ArrangementDiagram: View {
    let ids: [CGDirectDisplayID]

    var body: some View {
        GeometryReader { geo in
            let frames = ids.map { ($0, CGDisplayBounds($0)) }
            let union = frames.reduce(CGRect.null) { $0.union($1.1) }
            let inset: CGFloat = 16
            let scale = union.isNull ? 1 : min((geo.size.width - 2 * inset) / union.width, (geo.size.height - 2 * inset) / union.height)
            let size = CGSize(width: union.width * scale, height: union.height * scale)
            let origin = CGPoint(x: (geo.size.width - size.width) / 2, y: (geo.size.height - size.height) / 2)
            ZStack(alignment: .topLeading) {
                ForEach(frames, id: \.0) { id, rect in
                    let r = CGRect(x: origin.x + (rect.minX - union.minX) * scale, y: origin.y + (rect.minY - union.minY) * scale,
                                   width: rect.width * scale, height: rect.height * scale)
                    ZStack(alignment: .top) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.accentColor.opacity(0.35))
                            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.primary.opacity(0.5), lineWidth: 1))
                        if CGDisplayIsMain(id) != 0 {
                            Rectangle().fill(.white).frame(height: 5)
                        }
                        Text(DisplayHelper.name(of: id))
                            .font(.system(size: 10))
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .padding(4)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(width: r.width, height: r.height)
                    .offset(x: r.minX, y: r.minY)
                }
            }
        }
    }
}
