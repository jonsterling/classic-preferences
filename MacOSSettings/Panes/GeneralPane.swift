import SwiftUI

struct GeneralPane: View {
    private enum Appearance: String, CaseIterable { case light = "Light", dark = "Dark", auto = "Auto" }

    @State private var appearance: Appearance = .light
    @State private var accent: Int? = nil

    private static let accentColors: [(Int?, String, Color)] = [
        (nil, "Multicolor", .clear), (4, "Blue", .blue), (5, "Purple", .purple), (6, "Pink", .pink),
        (0, "Red", .red), (1, "Orange", .orange), (2, "Yellow", .yellow), (3, "Green", .green), (-1, "Graphite", .gray),
    ]

    private static let highlightColors: [(String?, String)] = [
        (nil, "Accent Color"),
        ("0.698039 0.843137 1.000000 Blue", "Blue"),
        ("0.968627 0.831373 1.000000 Purple", "Purple"),
        ("1.000000 0.749020 0.823529 Pink", "Pink"),
        ("1.000000 0.733333 0.721569 Red", "Red"),
        ("1.000000 0.874510 0.701961 Orange", "Orange"),
        ("1.000000 0.937255 0.690196 Yellow", "Yellow"),
        ("0.752941 0.964706 0.678431 Green", "Green"),
        ("0.847059 0.847059 0.862745 Graphite", "Graphite"),
    ]

    private static let colorKicks: [Kick] = [
        .notify("AppleColorPreferencesChangedNotification"),
        .notify("AppleAquaColorVariantChanged"),
    ]

    var body: some View {
        PrefForm {
            Picker("Appearance:", selection: Binding(get: { appearance }, set: setAppearance)) {
                ForEach(Appearance.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .horizontalRadioGroupLayout()
            .searchTarget("general.appearance")

            PrefRow("Accent color:") {
                HStack(spacing: 7) {
                    ForEach(Self.accentColors, id: \.1) { value, name, color in
                        AccentSwatch(color: color, multicolor: value == nil, selected: accent == value)
                            .help(name)
                            .onTapGesture { setAccent(value) }
                    }
                }
            }
            .searchTarget("general.accent-color")

            DefaultsPicker(title: "Highlight color:", domain: Prefs.global, key: "AppleHighlightColor",
                           defaultValue: nil, options: Self.highlightColors, kicks: Self.colorKicks)
                .searchTarget("general.highlight-color")

            DefaultsPicker(title: "Sidebar icon size:", domain: Prefs.global, key: "NSTableViewDefaultSizeMode",
                           defaultValue: 2, options: [(1, "Small"), (2, "Medium"), (3, "Large")])
                .searchTarget("general.sidebar-icon-size")

            DefaultsToggle(title: "Allow wallpaper tinting in windows", domain: Prefs.global,
                           key: "AppleReduceDesktopTinting", defaultValue: true, inverted: true,
                           kicks: [.notify("AppleReduceDesktopTintingChanged")])
                .searchTarget("general.wallpaper-tinting")

            Divider()

            DefaultsPicker(title: "Show scroll bars:", domain: Prefs.global, key: "AppleShowScrollBars",
                           defaultValue: "Automatic",
                           options: [("Automatic", "Automatically based on mouse or trackpad"),
                                     ("WhenScrolling", "When scrolling"),
                                     ("Always", "Always")],
                           style: .radio, kicks: [.notify("AppleShowScrollBarsSettingChanged")])
                .searchTarget("general.show-scroll-bars")

            DefaultsPicker(title: "Click in the scroll bar to:", domain: Prefs.global, key: "AppleScrollerPagingBehavior",
                           defaultValue: false,
                           options: [(false, "Jump to the next page"), (true, "Jump to the spot that’s clicked")],
                           style: .radio, kicks: [.notify("AppleNoRedisplayAppearancePreferenceChanged")])
                .searchTarget("general.scroll-bar-click")

            Divider()

            DefaultBrowserPicker()
                .searchTarget("general.default-web-browser")

            DefaultsPicker(title: "Prefer tabs:", domain: Prefs.global, key: "AppleWindowTabbingMode",
                           defaultValue: "fullscreen",
                           options: [("manual", "never"), ("fullscreen", "in full screen"), ("always", "always")])
                .searchTarget("general.prefer-tabs")

            DefaultsToggle(title: "Ask to keep changes when closing documents", domain: Prefs.global,
                           key: "NSCloseAlwaysConfirmsChanges")
                .searchTarget("general.ask-keep-changes")
            DefaultsToggle(title: "Close windows when quitting an app", domain: Prefs.global,
                           key: "NSQuitAlwaysKeepsWindows", defaultValue: true, inverted: true)
                .searchTarget("general.close-windows-on-quit")
            NoteText("When selected, open documents and windows will not be restored when you re-open an app.")
        }
        .onAppear(perform: load)
    }

    private func load() {
        if PrivateAPI.appearanceSwitchesAutomatically == true {
            appearance = .auto
        } else {
            let dark = PrivateAPI.isDarkMode ?? (Prefs.value("AppleInterfaceStyle", domain: Prefs.global) as? String == "Dark")
            appearance = dark ? .dark : .light
        }
        accent = Prefs.value("AppleAccentColor", domain: Prefs.global) as? Int
    }

    private func setAppearance(_ value: Appearance) {
        appearance = value
        switch value {
        case .auto:
            PrivateAPI.setAppearanceSwitchesAutomatically(true)
        case .light, .dark:
            PrivateAPI.setAppearanceSwitchesAutomatically(false)
            PrivateAPI.setDarkMode(value == .dark)
        }
    }

    private func setAccent(_ value: Int?) {
        accent = value
        Prefs.set("AppleAccentColor", value, domain: Prefs.global)
        Kick.apply(Self.colorKicks)
    }
}

private struct AccentSwatch: View {
    let color: Color
    let multicolor: Bool
    let selected: Bool

    var body: some View {
        Circle()
            .fill(multicolor
                  ? AnyShapeStyle(AngularGradient(colors: [.red, .orange, .yellow, .green, .blue, .purple, .pink, .red], center: .center))
                  : AnyShapeStyle(color.gradient))
            .frame(width: 18, height: 18)
            .overlay(Circle().strokeBorder(Color.black.opacity(0.15)))
            .overlay {
                if selected { Circle().fill(.white).frame(width: 6, height: 6) }
            }
            .contentShape(Circle())
    }
}

private struct DefaultBrowserPicker: View {
    @State private var browsers: [URL] = []
    @State private var current: URL?

    private let probe = URL(string: "https://www.apple.com")!

    var body: some View {
        Picker("Default web browser:", selection: Binding(get: { current }, set: setBrowser)) {
            ForEach(browsers, id: \.self) { url in
                Label {
                    Text(FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""))
                } icon: {
                    Image(nsImage: browserIcon(for: url))
                }
                .tag(Optional(url))
            }
        }
        .fixedSize()
        .onAppear {
            browsers = NSWorkspace.shared.urlsForApplications(toOpen: probe)
            current = NSWorkspace.shared.urlForApplication(toOpen: probe)
        }
    }

    private func browserIcon(for url: URL) -> NSImage {
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 16, height: 16)
        return icon
    }

    private func setBrowser(_ url: URL?) {
        guard let url else { return }
        // macOS asks the user to confirm the change in its own dialog.
        NSWorkspace.shared.setDefaultApplication(at: url, toOpenURLsWithScheme: "http") { error in
            DispatchQueue.main.async {
                if let error, (error as NSError).code != NSUserCancelledError {
                    AppModel.shared.showError(error.localizedDescription)
                }
                current = NSWorkspace.shared.urlForApplication(toOpen: probe)
            }
        }
    }
}
