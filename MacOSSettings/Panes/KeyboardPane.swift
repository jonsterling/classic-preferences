import SwiftUI
import Carbon

struct KeyboardPane: View {
    var body: some View {
        PrefTabView {
            KeyboardTab().prefTab("Keyboard")
            KeyboardTextTab().prefTab("Text")
            KeyboardShortcutsTab().prefTab("Shortcuts")
            KeyboardInputSourcesTab().prefTab("Input Sources")
        }
    }
}

// MARK: - Keyboard

private struct KeyboardTab: View {
    /// Classic slider stops (units of 15 ms), slow → fast.
    private static let repeatStops: [Double] = [120, 90, 60, 30, 12, 6, 2]
    /// Classic slider stops, long → short.
    private static let delayStops: [Double] = [120, 94, 68, 35, 25, 15]

    private static func nearestIndex(_ stops: [Double], _ value: Double) -> Double {
        let index = stops.indices.min { abs(stops[$0] - value) < abs(stops[$1] - value) } ?? 0
        return Double(index)
    }

    @State private var keyboardNav = false
    @State private var navLoaded = false

    var body: some View {
        PrefForm {
            DefaultsSlider(title: "Key Repeat:", domain: Prefs.global, key: "KeyRepeat", defaultValue: 6,
                           range: 0...Double(Self.repeatStops.count - 1), step: 1,
                           minLabel: "Slow", maxLabel: "Fast", storeAsInt: true,
                           transform: { Self.repeatStops[Int($0.rounded())] },
                           inverseTransform: { Self.nearestIndex(Self.repeatStops, $0) },
                           kicks: [.activateSettings])
            .searchTarget("keyboard.key-repeat")

            DefaultsSlider(title: "Delay Until Repeat:", domain: Prefs.global, key: "InitialKeyRepeat", defaultValue: 25,
                           range: 0...Double(Self.delayStops.count - 1), step: 1,
                           minLabel: "Long", maxLabel: "Short", storeAsInt: true,
                           transform: { Self.delayStops[Int($0.rounded())] },
                           inverseTransform: { Self.nearestIndex(Self.delayStops, $0) },
                           kicks: [.activateSettings])
            .searchTarget("keyboard.delay-until-repeat")

            PrefRow("") { NoteText("Changes to the repeat rate and delay apply after you log out and back in.") }

            Divider()

            DefaultsPicker(title: "Press 🌐 key to:", domain: "com.apple.HIToolbox", key: "AppleFnUsageType",
                           defaultValue: 2,
                           options: [(0, "Do Nothing"), (1, "Change Input Source"),
                                     (2, "Show Emoji & Symbols"), (3, "Start Dictation")],
                           kicks: [.activateSettings])
            .searchTarget("keyboard.globe-key")

            Section {
                DefaultsToggle(title: "Use F1, F2, etc. keys as standard function keys", domain: Prefs.global,
                               key: "com.apple.keyboard.fnState", kicks: [.activateSettings])
                    .searchTarget("keyboard.function-keys")
                NoteText("When this option is selected, press the Fn key to use the special features printed on each key.")

                Toggle("Use keyboard navigation to move focus between controls", isOn: Binding(
                    get: { keyboardNav }, set: setKeyboardNav))
                .searchTarget("keyboard.keyboard-navigation")
                NoteText("Press Control+F7 to turn this option on or off.")
            }

            Divider()

            SystemSettingsLink(title: "Modifier Keys…", paneID: "com.apple.Keyboard-Settings.extension",
                               detail: "Change what Caps Lock, Control, Option, Command and Fn do. Opens Keyboard settings; click “Keyboard Shortcuts…”, then “Modifier Keys…”.")
                .searchTarget("keyboard.modifier-keys")
        }
        .onAppear {
            guard !navLoaded else { return }
            let mode: Int = Prefs.get("AppleKeyboardUIMode", domain: Prefs.global, default: 0)
            keyboardNav = mode & 2 != 0
            navLoaded = true
        }
    }

    private func setKeyboardNav(_ on: Bool) {
        keyboardNav = on
        Prefs.set("AppleKeyboardUIMode", on ? 2 : 0, domain: Prefs.global)
        Kick.apply([.notify("com.apple.KeyboardUIModeDidChange"), .activateSettings])
    }
}

// MARK: - Text

private struct KeyboardTextTab: View {
    var body: some View {
        PrefForm {
            Section {
                DefaultsToggle(title: "Correct spelling automatically", domain: Prefs.global,
                               key: "NSAutomaticSpellingCorrectionEnabled", defaultValue: true)
                    .searchTarget("keyboard.correct-spelling")
                DefaultsToggle(title: "Capitalize words automatically", domain: Prefs.global,
                               key: "NSAutomaticCapitalizationEnabled", defaultValue: true)
                    .searchTarget("keyboard.capitalize-automatically")
                DefaultsToggle(title: "Add period with double-space", domain: Prefs.global,
                               key: "NSAutomaticPeriodSubstitutionEnabled", defaultValue: true)
                    .searchTarget("keyboard.period-with-double-space")
                MultiKeyToggle(title: "Use smart quotes and dashes", domain: Prefs.global,
                               keys: ["NSAutomaticQuoteSubstitutionEnabled", "NSAutomaticDashSubstitutionEnabled"],
                               defaultValue: true)
                    .searchTarget("keyboard.smart-quotes-and-dashes")
            }
            NoteText("These options apply to apps you open after changing them.")

            Divider()

            SystemSettingsLink(title: "Text Replacements…", paneID: "com.apple.Keyboard-Settings.extension",
                               detail: "Replace short abbreviations with longer text as you type. Opens Keyboard settings; look under Text Input.")
                .searchTarget("keyboard.text-replacements")
        }
    }
}

/// A checkbox that mirrors one boolean into several keys (on only when all of them are on).
private struct MultiKeyToggle: View {
    let title: String
    let domain: String
    let keys: [String]
    let defaultValue: Bool

    @State private var isOn = false
    @State private var loaded = false

    var body: some View {
        Toggle(title, isOn: Binding(
            get: { isOn },
            set: { newValue in
                isOn = newValue
                for key in keys { Prefs.set(key, newValue, domain: domain) }
            }
        ))
        .onAppear {
            guard !loaded else { return }
            isOn = keys.allSatisfy { Prefs.bool($0, domain: domain, default: defaultValue) }
            loaded = true
        }
    }
}

// MARK: - Shortcuts

private struct HotKeyDef: Identifiable {
    let id: Int
    let name: String
    let defaultEnabled: Bool
    /// [ascii, virtual key code, modifier mask] as stored by macOS.
    let defaultParams: [Int]
}

private struct HotKeyCategory: Identifiable {
    let name: String
    let symbol: String
    let keys: [HotKeyDef]
    var id: String { name }
}

private enum HotKeyMod {
    static let shift = 131_072, control = 262_144, option = 524_288, command = 1_048_576
    static let fn = 8_388_608
}

private enum HotKeys {
    static let domain = "com.apple.symbolichotkeys"
    static let key = "AppleSymbolicHotKeys"

    private static func fkey(_ code: Int, ctrl: Bool = true, cmd: Bool = false) -> [Int] {
        [65535, code, HotKeyMod.fn | (ctrl ? HotKeyMod.control : 0) | (cmd ? HotKeyMod.command : 0)]
    }

    private static func desktop(_ n: Int, _ code: Int) -> HotKeyDef {
        HotKeyDef(id: 117 + n, name: "Switch to Desktop \(n)", defaultEnabled: false,
                  defaultParams: [48 + n, code, HotKeyMod.control])
    }

    static let categories: [HotKeyCategory] = [
        HotKeyCategory(name: "Launchpad & Dock", symbol: "dock.rectangle", keys: [
            HotKeyDef(id: 52, name: "Turn Dock Hiding On/Off", defaultEnabled: true,
                      defaultParams: [100, 2, HotKeyMod.option | HotKeyMod.command]),
        ]),
        HotKeyCategory(name: "Mission Control", symbol: "rectangle.3.group", keys: [
            HotKeyDef(id: 32, name: "Mission Control", defaultEnabled: true,
                      defaultParams: [65535, 126, HotKeyMod.fn | HotKeyMod.control]),
            HotKeyDef(id: 33, name: "Application windows", defaultEnabled: true,
                      defaultParams: [65535, 125, HotKeyMod.fn | HotKeyMod.control]),
            HotKeyDef(id: 36, name: "Show Desktop", defaultEnabled: true,
                      defaultParams: [65535, 103, HotKeyMod.fn]),
            HotKeyDef(id: 79, name: "Move left a space", defaultEnabled: true,
                      defaultParams: [65535, 123, HotKeyMod.fn | HotKeyMod.control]),
            HotKeyDef(id: 81, name: "Move right a space", defaultEnabled: true,
                      defaultParams: [65535, 124, HotKeyMod.fn | HotKeyMod.control]),
            desktop(1, 18), desktop(2, 19), desktop(3, 20), desktop(4, 21),
        ]),
        HotKeyCategory(name: "Keyboard", symbol: "keyboard", keys: [
            HotKeyDef(id: 12, name: "Turn keyboard access on or off", defaultEnabled: true,
                      defaultParams: fkey(122)),
            HotKeyDef(id: 7, name: "Move focus to the menu bar", defaultEnabled: true, defaultParams: fkey(120)),
            HotKeyDef(id: 8, name: "Move focus to the Dock", defaultEnabled: true, defaultParams: fkey(99)),
            HotKeyDef(id: 9, name: "Move focus to active or next window", defaultEnabled: true, defaultParams: fkey(118)),
            HotKeyDef(id: 10, name: "Move focus to the window toolbar", defaultEnabled: true, defaultParams: fkey(96)),
            HotKeyDef(id: 11, name: "Move focus to the floating window", defaultEnabled: true, defaultParams: fkey(97)),
            HotKeyDef(id: 13, name: "Change the way Tab moves focus", defaultEnabled: true, defaultParams: fkey(98)),
            HotKeyDef(id: 57, name: "Move focus to status menus", defaultEnabled: true, defaultParams: fkey(100)),
            HotKeyDef(id: 27, name: "Move focus to next window in application", defaultEnabled: true,
                      defaultParams: [96, 50, HotKeyMod.command]),
        ]),
        HotKeyCategory(name: "Input Sources", symbol: "globe", keys: [
            HotKeyDef(id: 60, name: "Select the previous input source", defaultEnabled: true,
                      defaultParams: [32, 49, HotKeyMod.control]),
            HotKeyDef(id: 61, name: "Select next source in Input menu", defaultEnabled: true,
                      defaultParams: [32, 49, HotKeyMod.control | HotKeyMod.option]),
        ]),
        HotKeyCategory(name: "Screenshots", symbol: "camera.viewfinder", keys: [
            HotKeyDef(id: 28, name: "Save picture of screen as a file", defaultEnabled: true,
                      defaultParams: [51, 20, HotKeyMod.shift | HotKeyMod.command]),
            HotKeyDef(id: 29, name: "Copy picture of screen to the clipboard", defaultEnabled: true,
                      defaultParams: [51, 20, HotKeyMod.control | HotKeyMod.shift | HotKeyMod.command]),
            HotKeyDef(id: 30, name: "Save picture of selected area as a file", defaultEnabled: true,
                      defaultParams: [52, 21, HotKeyMod.shift | HotKeyMod.command]),
            HotKeyDef(id: 31, name: "Copy picture of selected area to the clipboard", defaultEnabled: true,
                      defaultParams: [52, 21, HotKeyMod.control | HotKeyMod.shift | HotKeyMod.command]),
            HotKeyDef(id: 184, name: "Screenshot and recording options", defaultEnabled: true,
                      defaultParams: [53, 23, HotKeyMod.shift | HotKeyMod.command]),
        ]),
        HotKeyCategory(name: "Spotlight", symbol: "magnifyingglass", keys: [
            HotKeyDef(id: 64, name: "Show Spotlight search", defaultEnabled: true,
                      defaultParams: [32, 49, HotKeyMod.command]),
            HotKeyDef(id: 65, name: "Show Finder search window", defaultEnabled: false,
                      defaultParams: [32, 49, HotKeyMod.command | HotKeyMod.option]),
        ]),
        HotKeyCategory(name: "Accessibility", symbol: "accessibility", keys: [
            HotKeyDef(id: 15, name: "Turn zoom on or off", defaultEnabled: false,
                      defaultParams: [56, 28, HotKeyMod.command | HotKeyMod.option]),
            HotKeyDef(id: 17, name: "Zoom in", defaultEnabled: false,
                      defaultParams: [61, 24, HotKeyMod.command | HotKeyMod.option]),
            HotKeyDef(id: 19, name: "Zoom out", defaultEnabled: false,
                      defaultParams: [45, 27, HotKeyMod.command | HotKeyMod.option]),
            HotKeyDef(id: 59, name: "Turn VoiceOver on or off", defaultEnabled: true,
                      defaultParams: [65535, 96, HotKeyMod.fn | HotKeyMod.command]),
        ]),
    ]

    static func load() -> [String: Any] {
        Prefs.value(key, domain: domain) as? [String: Any] ?? [:]
    }

    static func isEnabled(_ def: HotKeyDef, in dict: [String: Any]) -> Bool {
        guard let entry = dict[String(def.id)] as? [String: Any],
              let enabled = entry["enabled"] as? NSNumber else { return def.defaultEnabled }
        return enabled.boolValue
    }

    static func params(_ def: HotKeyDef, in dict: [String: Any]) -> [Int] {
        if let entry = dict[String(def.id)] as? [String: Any],
           let value = entry["value"] as? [String: Any],
           let params = value["parameters"] as? [NSNumber], params.count == 3 {
            return params.map(\.intValue)
        }
        return def.defaultParams
    }

    static func set(_ def: HotKeyDef, enabled: Bool, in dict: inout [String: Any]) {
        var entry = dict[String(def.id)] as? [String: Any] ?? [:]
        entry["enabled"] = enabled
        if enabled, entry["value"] == nil {
            entry["value"] = ["parameters": def.defaultParams, "type": "standard"] as [String: Any]
        }
        dict[String(def.id)] = entry
        Prefs.set(key, dict, domain: domain)
        Kick.apply([.activateSettings])
    }

    private static let keyNames: [Int: String] = [
        123: "←", 124: "→", 125: "↓", 126: "↑", 36: "↩", 48: "⇥", 49: "Space", 53: "⎋", 51: "⌫", 117: "⌦",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]

    /// "⌃⌥⇧⌘" glyphs plus key name for [ascii, keycode, modifiers].
    static func describe(_ p: [Int]) -> String {
        guard p.count == 3 else { return "" }
        let (ascii, code, mods) = (p[0], p[1], p[2])
        if code == 65535 && ascii == 65535 { return "Not set" }
        var text = ""
        if mods & HotKeyMod.control != 0 { text += "⌃" }
        if mods & HotKeyMod.option != 0 { text += "⌥" }
        if mods & HotKeyMod.shift != 0 { text += "⇧" }
        if mods & HotKeyMod.command != 0 { text += "⌘" }
        if let name = keyNames[code] {
            text += name
        } else if ascii != 65535, let scalar = Unicode.Scalar(ascii) {
            text += String(Character(scalar)).uppercased()
        } else {
            text += "(\(code))"
        }
        return text
    }
}

private struct KeyboardShortcutsTab: View {
    @State private var selection = HotKeys.categories[1].id
    @State private var dict: [String: Any] = [:]

    @ViewBuilder
    private func categoryRow(_ category: HotKeyCategory) -> some View {
        let label = Label(category.name, systemImage: category.symbol)
        switch category.name {
        case "Launchpad & Dock": label.searchTarget("keyboard.shortcut-dock-and-launchpad")
        case "Mission Control": label.searchTarget("keyboard.shortcut-mission-control")
        case "Keyboard": label.searchTarget("keyboard.shortcut-keyboard-focus")
        case "Input Sources": label.searchTarget("keyboard.shortcut-input-sources")
        case "Screenshots": label.searchTarget("keyboard.shortcut-screenshots")
        case "Spotlight": label.searchTarget("keyboard.shortcut-spotlight")
        case "Accessibility": label.searchTarget("keyboard.shortcut-accessibility")
        default: label
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                List(HotKeys.categories, selection: $selection) { category in
                    categoryRow(category)
                        .tag(category.id)
                }
                .frame(width: 190)

                List {
                    if let category = HotKeys.categories.first(where: { $0.id == selection }) {
                        ForEach(category.keys) { def in
                            HStack {
                                Toggle(def.name, isOn: Binding(
                                    get: { HotKeys.isEnabled(def, in: dict) },
                                    set: { newValue in
                                        HotKeys.set(def, enabled: newValue, in: &dict)
                                    }))
                                Spacer(minLength: 8)
                                Text(HotKeys.describe(HotKeys.params(def, in: dict)))
                                    .font(.system(size: 12, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .frame(height: 300)

            NoteText("Shortcut changes may apply only after you log out and back in. Keys are shown for the current settings; editing key combinations, App Shortcuts and Services are managed in System Settings.")

            HStack {
                Spacer()
                Button("Open Keyboard Shortcuts…") {
                    DeepLink.open("com.apple.Keyboard-Settings.extension", anchor: "KeyboardShortcutsSettings")
                }
                .controlSize(.small)
                .searchTarget("keyboard.open-keyboard-shortcuts")
            }
        }
        .padding(.top, 4)
        .onAppear { dict = HotKeys.load() }
    }
}

// MARK: - Input Sources

private struct InputSourceItem: Identifiable {
    let id: String
    let name: String
    let icon: NSImage?
    let isSelected: Bool
    let source: TISInputSource
}

private enum InputSources {
    private static func string(_ source: TISInputSource, _ key: CFString) -> String? {
        guard let ptr = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
    }

    private static func bool(_ source: TISInputSource, _ key: CFString) -> Bool {
        guard let ptr = TISGetInputSourceProperty(source, key) else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(ptr).takeUnretainedValue())
    }

    private static func item(_ source: TISInputSource) -> InputSourceItem? {
        guard let id = string(source, kTISPropertyInputSourceID),
              string(source, kTISPropertyInputSourceCategory) == (kTISCategoryKeyboardInputSource as String)
        else { return nil }
        var icon: NSImage?
        if let ptr = TISGetInputSourceProperty(source, kTISPropertyIconImageURL) {
            let url = Unmanaged<CFURL>.fromOpaque(ptr).takeUnretainedValue() as URL
            icon = NSImage(contentsOf: url)
        }
        return InputSourceItem(id: id, name: string(source, kTISPropertyLocalizedName) ?? id, icon: icon,
                               isSelected: bool(source, kTISPropertyInputSourceIsSelected), source: source)
    }

    /// Keyboard input sources; `enabledOnly` = those in the Input menu.
    static func list(enabledOnly: Bool) -> [InputSourceItem] {
        let filter = [kTISPropertyInputSourceIsSelectCapable: kCFBooleanTrue as Any] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, !enabledOnly)?.takeRetainedValue() as? [TISInputSource] else {
            return []
        }
        return list.compactMap(item)
    }
}

private struct KeyboardInputSourcesTab: View {
    @State private var enabled: [InputSourceItem] = []
    @State private var selectedID: String?
    @State private var showAdd = false
    @State private var showMenu = false
    @State private var menuLoaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 0) {
                    List(enabled, selection: $selectedID) { item in
                        HStack(spacing: 8) {
                            if let icon = item.icon {
                                Image(nsImage: icon).resizable().scaledToFit().frame(width: 18, height: 18)
                            } else {
                                Image(systemName: "keyboard").frame(width: 18, height: 18)
                            }
                            Text(item.name)
                            Spacer()
                            if item.isSelected { Image(systemName: "checkmark").foregroundStyle(.secondary) }
                        }
                        .tag(item.id)
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { select(item) }
                    }
                    .frame(height: 250)
                    .searchTarget("keyboard.input-source-list")

                    HStack(spacing: 0) {
                        Button { showAdd = true } label: { Image(systemName: "plus").frame(width: 24, height: 20) }
                            .searchTarget("keyboard.add-input-source")
                        Button { removeSelected() } label: { Image(systemName: "minus").frame(width: 24, height: 20) }
                            .disabled(selectedItem == nil || enabled.count < 2)
                            .searchTarget("keyboard.remove-input-source")
                        Spacer()
                        Button("Use Selected") { if let item = selectedItem { select(item) } }
                            .controlSize(.small)
                            .disabled(selectedItem == nil || selectedItem?.isSelected == true)
                    }
                    .buttonStyle(.borderless)
                    .padding(4)
                }
                .frame(width: 280)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Input sources").font(.headline)
                    NoteText("Click “+” to add a keyboard layout to the input menu. Double-click an entry or choose “Use Selected” to switch to it. Select an entry and click “–” to remove it; at least one input source must remain.")
                    Divider()
                    Toggle("Show Input menu in menu bar", isOn: Binding(
                        get: { showMenu },
                        set: { showMenu = $0; Prefs.set("visible", $0, domain: "com.apple.TextInputMenu") }))
                    .searchTarget("keyboard.show-input-menu")
                    NoteText("Switch with the shortcuts in the Shortcuts tab. This option may need a log out to take effect.")
                    Spacer()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.top, 4)
        .onAppear {
            reload()
            if !menuLoaded {
                showMenu = Prefs.bool("visible", domain: "com.apple.TextInputMenu")
                menuLoaded = true
            }
        }
        .sheet(isPresented: $showAdd) {
            AddInputSourceSheet(enabledIDs: Set(enabled.map(\.id))) { reload() }
        }
    }

    private var selectedItem: InputSourceItem? { enabled.first { $0.id == selectedID } }

    private func reload() {
        enabled = InputSources.list(enabledOnly: true)
    }

    private func select(_ item: InputSourceItem) {
        let status = TISSelectInputSource(item.source)
        if status != noErr { AppModel.shared.showError("Couldn’t switch to “\(item.name)” (error \(status)).") }
        reload()
    }

    private func removeSelected() {
        guard let item = selectedItem else { return }
        let status = TISDisableInputSource(item.source)
        if status != noErr { AppModel.shared.showError("Couldn’t remove “\(item.name)” (error \(status)).") }
        selectedID = nil
        reload()
    }
}

private struct AddInputSourceSheet: View {
    let enabledIDs: Set<String>
    let onDone: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var items: [InputSourceItem] = []
    @State private var picked: String?
    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Add an input source").font(.headline)
            TextField("Search", text: $query).textFieldStyle(.roundedBorder)
            List(filtered, selection: $picked) { item in
                HStack(spacing: 8) {
                    if let icon = item.icon {
                        Image(nsImage: icon).resizable().scaledToFit().frame(width: 18, height: 18)
                    } else {
                        Image(systemName: "keyboard").frame(width: 18, height: 18)
                    }
                    Text(item.name)
                }
                .tag(item.id)
            }
            .frame(width: 360, height: 280)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Add") { add() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(picked == nil)
            }
        }
        .padding(16)
        .onAppear {
            items = InputSources.list(enabledOnly: false)
                .filter { !enabledIDs.contains($0.id) }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    private var filtered: [InputSourceItem] {
        query.isEmpty ? items : items.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    private func add() {
        guard let item = items.first(where: { $0.id == picked }) else { return }
        let status = TISEnableInputSource(item.source)
        if status != noErr { AppModel.shared.showError("Couldn’t add “\(item.name)” (error \(status)).") }
        onDone()
        dismiss()
    }
}
