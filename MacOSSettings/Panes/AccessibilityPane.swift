import SwiftUI
import AppKit
import MediaAccessibility

private let accessibilityPaneID = "com.apple.Accessibility-Settings.extension"

// MARK: - Categories

private enum AXCategory: String, CaseIterable, Identifiable {
    case voiceOver, zoom, display, spokenContent, descriptions, captions, audio, keyboard, pointer, switchControl
    var id: String { rawValue }

    var title: String {
        switch self {
        case .voiceOver: return "VoiceOver"
        case .zoom: return "Zoom"
        case .display: return "Display"
        case .spokenContent: return "Spoken Content"
        case .descriptions: return "Descriptions"
        case .captions: return "Captions"
        case .audio: return "Audio"
        case .keyboard: return "Keyboard"
        case .pointer: return "Pointer Control"
        case .switchControl: return "Switch Control"
        }
    }

    var icon: String {
        switch self {
        case .voiceOver: return "voice-over"
        case .zoom: return "zoom"
        case .display: return "display"
        case .spokenContent: return "spoken-content"
        case .descriptions: return "audio-descriptions"
        case .captions: return "subtitles-and-captioning"
        case .audio: return "hearing"
        case .keyboard: return "keyboard"
        case .pointer: return "trackpad-and-mouse"
        case .switchControl: return "switch-control"
        }
    }
}

// MARK: - Pane

struct AccessibilityPane: View {
    @State private var selection: AXCategory = .display

    var body: some View {
        HStack(spacing: 0) {
            List(AXCategory.allCases, selection: $selection) { category in
                Label {
                    Text(category.title)
                } icon: {
                    PaneIconView(icon: .uti(category.icon), size: 20)
                }
                .tag(category)
            }
            .listStyle(.sidebar)
            .frame(width: 170)
            .prefSection { title in
                guard let category = AXCategory.allCases.first(where: { $0.title == title }) else { return false }
                selection = category
                return true
            }

            Divider()

            ScrollView {
                detail
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 420)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.03)))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.12)))
    }

    @ViewBuilder private var detail: some View {
        switch selection {
        case .voiceOver: VoiceOverDetail()
        case .zoom: ZoomDetail()
        case .display: DisplayDetail()
        case .captions: CaptionsDetail()
        case .audio: AudioDetail()
        case .spokenContent:
            LinkDetail(title: "Spoken Content", text: "Have your Mac speak selected text, announcements and items under the pointer.", anchor: "Spoken_Content")
        case .descriptions:
            LinkDetail(title: "Descriptions", text: "Have your Mac play audio descriptions for video when available.", anchor: "Media_Descriptions")
        case .keyboard:
            LinkDetail(title: "Keyboard", text: "Sticky Keys, Slow Keys, Full Keyboard Access and the Accessibility Keyboard.", anchor: "Keyboard")
        case .pointer:
            LinkDetail(title: "Pointer Control", text: "Mouse Keys, double-click speed, scrolling speed and alternate pointer actions.", anchor: "Pointer_Control")
        case .switchControl:
            LinkDetail(title: "Switch Control", text: "Control your Mac with one or more adaptive switches.", anchor: "Switch_Control")
        }
    }
}

// MARK: - Simple link-only categories

private struct LinkDetail: View {
    let title: String
    let text: String
    let anchor: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.headline)
            Text(text).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            UnsupportedBanner("macOS only allows these options to be changed in System Settings.")
            SystemSettingsLink(title: title, paneID: accessibilityPaneID, anchor: anchor)
        }
    }
}

// MARK: - VoiceOver

private struct VoiceOverDetail: View {
    @State private var running = false
    private let utility = URL(fileURLWithPath: "/System/Applications/Utilities/VoiceOver Utility.app")

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("VoiceOver").font(.headline)
            Text("VoiceOver is a screen reader that describes aloud what is on your screen.")
                .font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            StatusDot(running, running ? "VoiceOver is on" : "VoiceOver is off")
                .searchTarget("accessibility.voiceover-status")
            NoteText("Press Command-F5 to turn VoiceOver on or off.")
            HStack {
                Button("Open VoiceOver Utility…") { NSWorkspace.shared.open(utility) }
                    .disabled(!FileManager.default.fileExists(atPath: utility.path))
                    .searchTarget("accessibility.voiceover-utility")
            }
            Divider()
            SystemSettingsLink(title: "VoiceOver options", paneID: accessibilityPaneID, anchor: "VoiceOver")
                .searchTarget("accessibility.voiceover-options")
        }
        .onAppear(perform: refresh)
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didLaunchApplicationNotification)) { _ in refresh() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didTerminateApplicationNotification)) { _ in refresh() }
    }

    private func refresh() {
        running = NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == "com.apple.VoiceOver" }
    }
}

// MARK: - Zoom

private struct ZoomDetail: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Zoom").font(.headline)
            PrefForm {
                VerifiedToggle(title: "Use keyboard shortcuts to zoom", domain: "com.apple.universalaccess",
                               key: "closeViewHotkeysEnabled")
                    .searchTarget("accessibility.zoom-keyboard-shortcuts")
            }
            NoteText("With shortcuts on, press Option-Command-8 to turn zoom on or off, and Option-Command-+ / − to zoom in and out.")
            Divider()
            SystemSettingsLink(title: "Zoom style, scroll gesture and more", paneID: accessibilityPaneID, anchor: "Zoom")
                .searchTarget("accessibility.zoom-style")
        }
    }
}

/// A checkbox on a plain boolean key that checks the write really stuck.
private struct VerifiedToggle: View {
    let title: String
    let domain: String
    let key: String
    @State private var isOn = false

    var body: some View {
        Toggle(title, isOn: Binding(get: { isOn }, set: set))
            .onAppear { isOn = Prefs.bool(key, domain: domain) }
    }

    private func set(_ value: Bool) {
        let old = Prefs.value(key, domain: domain)
        isOn = value
        let ok = Prefs.set(key, value, domain: domain)
        if !ok || Prefs.bool(key, domain: domain) != value {
            Prefs.set(key, old, domain: domain)
            isOn = Prefs.bool(key, domain: domain)
            AppModel.shared.showError("macOS did not accept this change. Please change “\(title)” in System Settings ▸ Accessibility (this app may need Full Disk Access to write the setting).")
        }
    }
}

// MARK: - Display

private struct DisplayOption: Identifiable {
    let id: String
    let title: String
    let read: () -> Bool
    let legacyKey: String               // com.apple.universalaccess
    let accessibilityKey: String        // com.apple.Accessibility
}

@MainActor
private let displayOptions: [DisplayOption] = [
    DisplayOption(id: "invert", title: "Invert colors",
                  read: { NSWorkspace.shared.accessibilityDisplayShouldInvertColors },
                  legacyKey: "whiteOnBlack", accessibilityKey: "InvertColorsEnabled"),
    DisplayOption(id: "contrast", title: "Increase contrast",
                  read: { NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast },
                  legacyKey: "increaseContrast", accessibilityKey: "DarkenSystemColors"),
    DisplayOption(id: "transparency", title: "Reduce transparency",
                  read: { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency },
                  legacyKey: "reduceTransparency", accessibilityKey: "EnhancedBackgroundContrastEnabled"),
    DisplayOption(id: "motion", title: "Reduce motion",
                  read: { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion },
                  legacyKey: "reduceMotion", accessibilityKey: "ReduceMotionEnabled"),
    DisplayOption(id: "color", title: "Differentiate without color",
                  read: { NSWorkspace.shared.accessibilityDisplayShouldDifferentiateWithoutColor },
                  legacyKey: "differentiateWithoutColor", accessibilityKey: "DifferentiateWithoutColor"),
]

private struct DisplayDetail: View {
    @State private var values: [String: Bool] = [:]
    @State private var cursor: Double = 1
    @State private var hasCursor = false

    private let legacy = "com.apple.universalaccess"
    private let modern = "com.apple.Accessibility"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Display").font(.headline)
            PrefForm {
                Section {
                    ForEach(displayOptions) { option in
                        tagged(option, Toggle(option.title, isOn: Binding(get: { values[option.id] ?? false }, set: { set(option, $0) })))
                    }
                }
                if hasCursor {
                    Divider()
                    LabeledSlider(title: "Pointer size:", value: $cursor, range: 1...4,
                                  minLabel: "Normal", maxLabel: "Large",
                                  onLiveChange: { PrivateAPI.setCursorScale(Float($0)) })
                        .searchTarget("accessibility.pointer-size")
                }
            }
            NoteText("If macOS doesn’t accept a change made here, it is undone and you’ll be told to make it in System Settings instead.")
            SystemSettingsLink(title: "Color filters, text size and more", paneID: accessibilityPaneID, anchor: "Display")
                .searchTarget("accessibility.color-filters")
        }
        .onAppear(perform: load)
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)) { _ in
            readValues()
        }
    }

    @ViewBuilder
    private func tagged(_ option: DisplayOption, _ view: some View) -> some View {
        switch option.id {
        case "invert": view.searchTarget("accessibility.invert-colors")
        case "contrast": view.searchTarget("accessibility.increase-contrast")
        case "transparency": view.searchTarget("accessibility.reduce-transparency")
        case "motion": view.searchTarget("accessibility.reduce-motion")
        case "color": view.searchTarget("accessibility.differentiate-without-color")
        default: view
        }
    }

    private func load() {
        readValues()
        if let scale = PrivateAPI.cursorScale {
            cursor = Double(scale)
            hasCursor = true
        }
    }

    private func readValues() {
        for option in displayOptions { values[option.id] = option.read() }
    }

    private func set(_ option: DisplayOption, _ value: Bool) {
        let previous: [(String, String, Any?)] = [
            (legacy, option.legacyKey, Prefs.value(option.legacyKey, domain: legacy)),
            (modern, option.accessibilityKey, Prefs.value(option.accessibilityKey, domain: modern)),
        ]
        values[option.id] = value
        var wrote = Prefs.set(option.accessibilityKey, value, domain: modern)
        wrote = Prefs.set(option.legacyKey, value, domain: legacy) && wrote
        Kick.notify("com.apple.accessibility.defaultsChanged").apply()

        // Did the system pick it up? NSWorkspace is the source of truth.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            let actual = option.read()
            if actual != value || !wrote {
                for (domain, key, old) in previous { Prefs.set(key, old, domain: domain) }
                values[option.id] = actual
                AppModel.shared.showError("macOS did not apply “\(option.title)”. This option can only be changed in System Settings ▸ Accessibility ▸ Display (writing it may also require Full Disk Access).")
            }
        }
    }
}

// MARK: - Captions

private struct CaptionsDetail: View {
    @State private var preferSDH = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Captions").font(.headline)
            PrefForm {
                Toggle("Prefer closed captions and SDH", isOn: Binding(get: { preferSDH }, set: set))
                    .searchTarget("accessibility.prefer-closed-captions-sdh")
            }
            NoteText("When available, closed captions and subtitles for the deaf and hard of hearing are used instead of regular subtitles.")
            Divider()
            SystemSettingsLink(title: "Caption style", paneID: accessibilityPaneID, anchor: "Captions",
                               detail: "Fonts, colors and backgrounds of captions.")
                .searchTarget("accessibility.caption-style")
        }
        .onAppear { preferSDH = MACaptionAppearanceGetDisplayType(.user) == .alwaysOn }
    }

    private func set(_ on: Bool) {
        preferSDH = on
        MACaptionAppearanceSetDisplayType(.user, on ? .alwaysOn : .automatic)
        let actual = MACaptionAppearanceGetDisplayType(.user) == .alwaysOn
        if actual != on {
            preferSDH = actual
            AppModel.shared.showError("macOS did not accept this change. Please change it in System Settings ▸ Accessibility ▸ Captions.")
        }
    }
}

// MARK: - Audio

private struct AudioDetail: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Audio").font(.headline)
            PrefForm {
                DefaultsToggle(title: "Flash the screen when an alert sound occurs", domain: Prefs.global,
                               key: "com.apple.sound.beep.flash")
                    .searchTarget("accessibility.flash-screen-on-alert")
            }
            Divider()
            SystemSettingsLink(title: "Play stereo audio as mono", paneID: accessibilityPaneID, anchor: "Audio")
                .searchTarget("accessibility.play-stereo-audio-as-mono")
        }
    }
}
