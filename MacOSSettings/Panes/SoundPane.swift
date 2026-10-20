import SwiftUI
import AppKit
import CoreAudio
import AudioToolbox

// MARK: - CoreAudio helpers

fileprivate struct AudioDev: Identifiable, Hashable {
    let id: AudioDeviceID
    let name: String
    let transport: String
    let hasOutput: Bool
    let hasInput: Bool
}

fileprivate enum CA {
    static func address(_ selector: AudioObjectPropertySelector,
                        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    static func has(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                    element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> Bool {
        var a = address(selector, scope: scope, element: element)
        return AudioObjectHasProperty(id, &a)
    }

    static func settable(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                         scope: AudioObjectPropertyScope, element: AudioObjectPropertyElement) -> Bool {
        var a = address(selector, scope: scope, element: element)
        guard AudioObjectHasProperty(id, &a) else { return false }
        var settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(id, &a, &settable) == noErr && settable.boolValue
    }

    static func getFloat(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                         scope: AudioObjectPropertyScope, element: AudioObjectPropertyElement) -> Float? {
        var a = address(selector, scope: scope, element: element)
        guard AudioObjectHasProperty(id, &a) else { return nil }
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &value) == noErr ? value : nil
    }

    @discardableResult
    static func setFloat(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                         scope: AudioObjectPropertyScope, element: AudioObjectPropertyElement, _ value: Float) -> Bool {
        var a = address(selector, scope: scope, element: element)
        var v = Float32(value)
        return AudioObjectSetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &v) == noErr
    }

    static func getUInt32(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                          scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                          element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> UInt32? {
        var a = address(selector, scope: scope, element: element)
        guard AudioObjectHasProperty(id, &a) else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &value) == noErr ? value : nil
    }

    @discardableResult
    static func setUInt32(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                          scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                          element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain, _ value: UInt32) -> Bool {
        var a = address(selector, scope: scope, element: element)
        var v = value
        return AudioObjectSetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &v) == noErr
    }

    static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var a = address(selector)
        guard AudioObjectHasProperty(id, &a) else { return nil }
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &value) == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }

    static func channels(_ id: AudioObjectID, scope: AudioObjectPropertyScope) -> Int {
        var a = address(kAudioDevicePropertyStreamConfiguration, scope: scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &a, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, raw) == noErr else { return 0 }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    static func deviceIDs() -> [AudioDeviceID] {
        var a = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    static func transportName(_ t: UInt32?) -> String {
        switch t {
        case kAudioDeviceTransportTypeBuiltIn?: return "Built-in"
        case kAudioDeviceTransportTypeUSB?: return "USB"
        case kAudioDeviceTransportTypeBluetooth?, kAudioDeviceTransportTypeBluetoothLE?: return "Bluetooth"
        case kAudioDeviceTransportTypeHDMI?: return "HDMI"
        case kAudioDeviceTransportTypeDisplayPort?: return "DisplayPort"
        case kAudioDeviceTransportTypeAirPlay?: return "AirPlay"
        case kAudioDeviceTransportTypeThunderbolt?: return "Thunderbolt"
        case kAudioDeviceTransportTypeFireWire?: return "FireWire"
        case kAudioDeviceTransportTypeVirtual?: return "Virtual"
        case kAudioDeviceTransportTypeAggregate?: return "Aggregate"
        default: return "Other"
        }
    }

    static func devices() -> [AudioDev] {
        deviceIDs().compactMap { id in
            if getUInt32(id, kAudioDevicePropertyIsHidden) == 1 { return nil }
            let transport = getUInt32(id, kAudioDevicePropertyTransportType)
            let out = channels(id, scope: kAudioObjectPropertyScopeOutput) > 0
            let inp = channels(id, scope: kAudioObjectPropertyScopeInput) > 0
            guard out || inp else { return nil }
            // Private aggregate devices created by the system are not user-selectable.
            if transport == kAudioDeviceTransportTypeAggregate, string(id, kAudioDevicePropertyDeviceUID)?.hasPrefix("CADefault") == true { return nil }
            return AudioDev(id: id, name: string(id, kAudioObjectPropertyName) ?? "Unknown", transport: transportName(transport),
                            hasOutput: out, hasInput: inp)
        }
    }

    static func defaultDevice(_ selector: AudioObjectPropertySelector) -> AudioDeviceID? {
        getUInt32(AudioObjectID(kAudioObjectSystemObject), selector)
    }

    @discardableResult
    static func setDefaultDevice(_ selector: AudioObjectPropertySelector, _ id: AudioDeviceID) -> Bool {
        setUInt32(AudioObjectID(kAudioObjectSystemObject), selector, id)
    }

    // MARK: Volume / mute / balance

    static let virtualMainVolume = AudioObjectPropertySelector(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
    static let virtualMainBalance = AudioObjectPropertySelector(kAudioHardwareServiceDeviceProperty_VirtualMainBalance)

    static func volume(_ dev: AudioDeviceID, output: Bool) -> Float? {
        let scope = output ? kAudioObjectPropertyScopeOutput : kAudioObjectPropertyScopeInput
        if output, let v = getFloat(dev, virtualMainVolume, scope: scope, element: kAudioObjectPropertyElementMain) { return v }
        if let v = getFloat(dev, kAudioDevicePropertyVolumeScalar, scope: scope, element: kAudioObjectPropertyElementMain) { return v }
        let l = getFloat(dev, kAudioDevicePropertyVolumeScalar, scope: scope, element: 1)
        let r = getFloat(dev, kAudioDevicePropertyVolumeScalar, scope: scope, element: 2)
        if let l, let r { return (l + r) / 2 }
        return l
    }

    static func canSetVolume(_ dev: AudioDeviceID, output: Bool) -> Bool {
        let scope = output ? kAudioObjectPropertyScopeOutput : kAudioObjectPropertyScopeInput
        if output, settable(dev, virtualMainVolume, scope: scope, element: kAudioObjectPropertyElementMain) { return true }
        return settable(dev, kAudioDevicePropertyVolumeScalar, scope: scope, element: kAudioObjectPropertyElementMain)
            || settable(dev, kAudioDevicePropertyVolumeScalar, scope: scope, element: 1)
    }

    static func setVolume(_ dev: AudioDeviceID, output: Bool, _ value: Float) {
        let scope = output ? kAudioObjectPropertyScopeOutput : kAudioObjectPropertyScopeInput
        if output, settable(dev, virtualMainVolume, scope: scope, element: kAudioObjectPropertyElementMain) {
            setFloat(dev, virtualMainVolume, scope: scope, element: kAudioObjectPropertyElementMain, value)
        } else if settable(dev, kAudioDevicePropertyVolumeScalar, scope: scope, element: kAudioObjectPropertyElementMain) {
            setFloat(dev, kAudioDevicePropertyVolumeScalar, scope: scope, element: kAudioObjectPropertyElementMain, value)
        } else {
            for ch: AudioObjectPropertyElement in [1, 2] where settable(dev, kAudioDevicePropertyVolumeScalar, scope: scope, element: ch) {
                setFloat(dev, kAudioDevicePropertyVolumeScalar, scope: scope, element: ch, value)
            }
        }
    }

    static func muteElement(_ dev: AudioDeviceID) -> AudioObjectPropertyElement? {
        for el: AudioObjectPropertyElement in [kAudioObjectPropertyElementMain, 1] where
            settable(dev, kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput, element: el) { return el }
        return nil
    }

    static func muted(_ dev: AudioDeviceID) -> Bool? {
        guard let el = muteElement(dev) else { return nil }
        return getUInt32(dev, kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput, element: el).map { $0 != 0 }
    }

    static func setMuted(_ dev: AudioDeviceID, _ on: Bool) {
        guard let el = muteElement(dev) else { return }
        setUInt32(dev, kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput, element: el, on ? 1 : 0)
    }

    /// Balance 0…1 (0.5 = centre): the virtual main balance when the device has one, else the stereo pan.
    private static func balanceSelector(_ dev: AudioDeviceID) -> AudioObjectPropertySelector? {
        for sel in [virtualMainBalance, AudioObjectPropertySelector(kAudioDevicePropertyStereoPan)]
        where settable(dev, sel, scope: kAudioObjectPropertyScopeOutput, element: kAudioObjectPropertyElementMain) {
            return sel
        }
        return nil
    }

    static func balance(_ dev: AudioDeviceID) -> Float? {
        guard let sel = balanceSelector(dev) else { return nil }
        return getFloat(dev, sel, scope: kAudioObjectPropertyScopeOutput, element: kAudioObjectPropertyElementMain)
    }

    static func setBalance(_ dev: AudioDeviceID, _ value: Float) {
        guard let sel = balanceSelector(dev) else { return }
        setFloat(dev, sel, scope: kAudioObjectPropertyScopeOutput, element: kAudioObjectPropertyElementMain, value)
    }
}

// MARK: - Observable state

@MainActor
fileprivate final class SoundModel: ObservableObject {
    @Published var devices: [AudioDev] = []
    @Published var defaultOutput: AudioDeviceID?
    @Published var defaultInput: AudioDeviceID?
    @Published var systemOutput: AudioDeviceID?
    @Published var volume: Double = 0
    @Published var canSetVolume = false
    @Published var muted = false
    @Published var canMute = false
    @Published var balance: Double = 0.5
    @Published var hasBalance = false
    @Published var inputVolume: Double = 0
    @Published var canSetInputVolume = false

    private var listening = false
    private var blocks: [(AudioObjectID, AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
    private var deviceBlocks: [(AudioObjectID, AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []

    var outputs: [AudioDev] { devices.filter(\.hasOutput) }
    var inputs: [AudioDev] { devices.filter(\.hasInput) }

    func start() {
        refresh()
        guard !listening else { return }
        listening = true
        let system = AudioObjectID(kAudioObjectSystemObject)
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice,
                         kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDefaultSystemOutputDevice] {
            add(system, CA.address(selector), into: &blocks)
        }
    }

    func stop() {
        remove(&blocks)
        remove(&deviceBlocks)
        listening = false
    }

    private func add(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress,
                     into list: inout [(AudioObjectID, AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)]) {
        var a = address
        guard AudioObjectHasProperty(id, &a) else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor in self?.refresh() }
        }
        if AudioObjectAddPropertyListenerBlock(id, &a, DispatchQueue.main, block) == noErr {
            list.append((id, address, block))
        }
    }

    private func remove(_ list: inout [(AudioObjectID, AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)]) {
        for (id, address, block) in list {
            var a = address
            AudioObjectRemovePropertyListenerBlock(id, &a, DispatchQueue.main, block)
        }
        list.removeAll()
    }

    func refresh() {
        devices = CA.devices()
        let oldOutput = defaultOutput
        defaultOutput = CA.defaultDevice(kAudioHardwarePropertyDefaultOutputDevice)
        defaultInput = CA.defaultDevice(kAudioHardwarePropertyDefaultInputDevice)
        systemOutput = CA.defaultDevice(kAudioHardwarePropertyDefaultSystemOutputDevice)

        if let out = defaultOutput {
            canSetVolume = CA.canSetVolume(out, output: true)
            volume = Double(CA.volume(out, output: true) ?? 0)
            canMute = CA.muteElement(out) != nil
            muted = CA.muted(out) ?? false
            if let b = CA.balance(out) { balance = Double(b); hasBalance = true } else { hasBalance = false }
        } else {
            canSetVolume = false; canMute = false; hasBalance = false
        }
        if let inp = defaultInput {
            canSetInputVolume = CA.canSetVolume(inp, output: false)
            inputVolume = Double(CA.volume(inp, output: false) ?? 0)
        } else {
            canSetInputVolume = false
        }

        if oldOutput != defaultOutput || deviceBlocks.isEmpty, let out = defaultOutput {
            remove(&deviceBlocks)
            add(out, CA.address(CA.virtualMainVolume, scope: kAudioObjectPropertyScopeOutput), into: &deviceBlocks)
            add(out, CA.address(kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput), into: &deviceBlocks)
            add(out, CA.address(kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput, element: 1), into: &deviceBlocks)
        }
    }

    // MARK: Actions

    func selectOutput(_ id: AudioDeviceID) {
        CA.setDefaultDevice(kAudioHardwarePropertyDefaultOutputDevice, id)
        // The classic pane kept alerts on the selected output unless told otherwise.
        if systemOutput == defaultOutput { CA.setDefaultDevice(kAudioHardwarePropertyDefaultSystemOutputDevice, id) }
        refresh()
    }

    func selectInput(_ id: AudioDeviceID) {
        CA.setDefaultDevice(kAudioHardwarePropertyDefaultInputDevice, id)
        refresh()
    }

    func selectSystemOutput(_ id: AudioDeviceID) {
        CA.setDefaultDevice(kAudioHardwarePropertyDefaultSystemOutputDevice, id)
        refresh()
    }

    func setVolume(_ v: Double) {
        guard let out = defaultOutput else { return }
        CA.setVolume(out, output: true, Float(v))
        if muted && v > 0 { setMuted(false) }
    }

    func setMuted(_ on: Bool) {
        guard let out = defaultOutput else { return }
        muted = on
        CA.setMuted(out, on)
    }

    func setBalance(_ v: Double) {
        guard let out = defaultOutput else { return }
        CA.setBalance(out, Float(v))
    }

    func setInputVolume(_ v: Double) {
        guard let inp = defaultInput else { return }
        CA.setVolume(inp, output: false, Float(v))
    }
}

// MARK: - Pane

struct SoundPane: View {
    @StateObject private var model = SoundModel()

    var body: some View {
        VStack(spacing: 14) {
            PrefTabView {
                SoundEffectsTab(model: model)
                    .prefTab("Sound Effects")
                DeviceTab(model: model, output: true)
                    .prefTab("Output")
                DeviceTab(model: model, output: false)
                    .prefTab("Input")
            }

            PrefForm {
                PrefRow("Output volume:") {
                    HStack(spacing: 8) {
                        Image(systemName: "speaker.fill").font(.system(size: 10)).foregroundStyle(.secondary)
                        Slider(value: Binding(get: { model.volume }, set: { model.volume = $0; model.setVolume($0) }), in: 0...1)
                            .frame(width: 240)
                            .disabled(!model.canSetVolume)
                        Image(systemName: "speaker.wave.3.fill").font(.system(size: 10)).foregroundStyle(.secondary)
                        Toggle("Mute", isOn: Binding(get: { model.muted }, set: { model.setMuted($0) }))
                            .disabled(!model.canMute)
                            .searchTarget("sound.mute")
                    }
                }
                .searchTarget("sound.output-volume")
            }
            if !model.canSetVolume && model.defaultOutput != nil {
                NoteText("The selected output device doesn’t support software volume control.")
            } else if !model.canMute && model.defaultOutput != nil {
                NoteText("The selected output device doesn’t support muting.")
            }
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }
}

// MARK: - Sound Effects tab

private struct AlertSound: Identifiable, Hashable {
    let path: String
    var id: String { path }
    var name: String { ((path as NSString).lastPathComponent as NSString).deletingPathExtension }
    var isUser: Bool { path.contains("/Library/Sounds") && !path.hasPrefix("/System") }
}

private struct SoundEffectsTab: View {
    @ObservedObject var model: SoundModel

    @State private var sounds: [AlertSound] = []
    @State private var selected: String?
    @State private var alertVolume: Double = 1
    @State private var startupSound: Bool?
    @State private var player: NSSound?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Select an alert sound:").font(.system(size: 12))
            Table(sounds, selection: Binding(get: { selected }, set: selectSound)) {
                TableColumn("Name") { Text($0.name) }
                TableColumn("Type") { Text($0.isUser ? "Custom" : "Built-in").foregroundStyle(.secondary) }
                    .width(80)
            }
            .frame(height: 130)
            .searchTarget("sound.alert-sound")

            PrefForm {
                Picker("Play sound effects through:", selection: Binding(
                    get: { effectsDevice }, set: setEffectsDevice)) {
                    Text("Selected sound output device").tag(AudioDeviceID(0))
                    Divider()
                    ForEach(model.outputs) { Text($0.name).tag($0.id) }
                }
                .fixedSize()
                .searchTarget("sound.play-effects-through")

                LabeledSlider(title: "Alert volume:", value: $alertVolume, range: 0...1,
                              onCommit: commitAlertVolume)
                    .searchTarget("sound.alert-volume")

                Section {
                    DefaultsToggle(title: "Play user interface sound effects", domain: "com.apple.systemsound",
                                   key: "com.apple.sound.uiaudio.enabled", defaultValue: true)
                        .searchTarget("sound.ui-sound-effects")
                    DefaultsToggle(title: "Play feedback when volume is changed", domain: Prefs.global,
                                   key: "com.apple.sound.beep.feedback", defaultValue: true)
                        .searchTarget("sound.volume-feedback")
                    if let startupSound {
                        Toggle("Play sound on startup", isOn: Binding(get: { startupSound }, set: setStartup))
                            .searchTarget("sound.startup-sound")
                    }
                }
            }
        }
        .padding(.top, 8)
        .onAppear(perform: load)
    }

    private var effectsDevice: AudioDeviceID {
        guard let sys = model.systemOutput, sys != model.defaultOutput else { return 0 }
        return sys
    }

    private func setEffectsDevice(_ id: AudioDeviceID) {
        if id == 0, let out = model.defaultOutput { model.selectSystemOutput(out) } else if id != 0 { model.selectSystemOutput(id) }
    }

    private func load() {
        var found: [AlertSound] = []
        let fm = FileManager.default
        let dirs = ["/System/Library/Sounds", fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Sounds").path,
                    "/Library/Sounds"]
        let exts: Set<String> = ["aiff", "aif", "wav", "caf", "mp3", "m4a", "aifc"]
        for dir in dirs {
            let files = ((try? fm.contentsOfDirectory(atPath: dir)) ?? []).sorted()
            for f in files where exts.contains((f as NSString).pathExtension.lowercased()) {
                found.append(AlertSound(path: dir + "/" + f))
            }
        }
        sounds = found
        if let path = Prefs.value("com.apple.sound.beep.sound", domain: Prefs.global) as? String {
            selected = found.first { $0.path == path }?.path
        }
        alertVolume = Prefs.get("com.apple.sound.beep.volume", domain: Prefs.global, default: 1.0)
        Task {
            let result = await Shell.runAsync("/usr/sbin/nvram", ["StartupMute"])
            // Absent variable or %00 → the startup chime plays.
            // Only a missing variable means "default" (chime plays); any other failure leaves the toggle hidden.
            if result.ok {
                startupSound = !result.out.contains("%01")
            } else if result.err.contains("not found") {
                startupSound = true
            }
        }
    }

    private func selectSound(_ path: String?) {
        selected = path
        guard let path else { return }
        Prefs.set("com.apple.sound.beep.sound", path, domain: Prefs.global)
        play(path)
    }

    private func play(_ path: String) {
        player?.stop()
        player = NSSound(contentsOfFile: path, byReference: true)
        player?.volume = Float(alertVolume)
        player?.play()
    }

    private func commitAlertVolume() {
        Prefs.set("com.apple.sound.beep.volume", alertVolume, domain: Prefs.global)
        if let selected { play(selected) } else { NSSound.beep() }
    }

    private func setStartup(_ on: Bool) {
        startupSound = on
        let value = on ? "%00" : "%01"
        let ok = Shell.runAdminReporting("/usr/sbin/nvram StartupMute=\(value)")
        Task {
            let result = await Shell.runAsync("/usr/sbin/nvram", ["StartupMute"])
            startupSound = ok ? !(result.ok && result.out.contains("%01")) : !on
        }
    }
}

// MARK: - Output / Input tabs

private struct DeviceTab: View {
    @ObservedObject var model: SoundModel
    let output: Bool

    var body: some View {
        let devices = output ? model.outputs : model.inputs
        VStack(alignment: .leading, spacing: 10) {
            Text(output ? "Select a device for sound output:" : "Select a device for sound input:")
                .font(.system(size: 12))
            if output {
                deviceTable(devices)
                    .searchTarget("sound.output-device")
            } else {
                deviceTable(devices)
                    .searchTarget("sound.input-device")
            }

            GroupBox {
                PrefForm {
                    if output {
                        if model.hasBalance {
                            LabeledSlider(title: "Balance:", value: Binding(get: { model.balance }, set: { model.balance = $0 }),
                                          range: 0...1, minLabel: "left", maxLabel: "right",
                                          onLiveChange: { model.setBalance($0) })
                                .searchTarget("sound.balance")
                        } else {
                            NoteText("The selected device has no settings.")
                        }
                    } else {
                        if model.canSetInputVolume {
                            LabeledSlider(title: "Input volume:", value: Binding(get: { model.inputVolume }, set: { model.inputVolume = $0 }),
                                          range: 0...1, minLabel: "", maxLabel: "",
                                          onLiveChange: { model.setInputVolume($0) })
                                .searchTarget("sound.input-volume")
                        } else {
                            NoteText("The selected device has no settings.")
                        }
                    }
                }
                .padding(6)
            } label: {
                Text("Settings for the selected device:").font(.system(size: 12))
            }
        }
        .padding(.top, 8)
    }

    private func deviceTable(_ devices: [AudioDev]) -> some View {
        Table(devices, selection: Binding(
            get: { output ? model.defaultOutput : model.defaultInput },
            set: { id in
                guard let id else { return }
                output ? model.selectOutput(id) : model.selectInput(id)
            })) {
            TableColumn("Name") { Text($0.name) }
            TableColumn("Type") { Text($0.transport).foregroundStyle(.secondary) }.width(110)
        }
        .frame(height: 140)
    }
}
