import SwiftUI

struct TrackpadPane: View {
    var body: some View {
        PrefTabView {
            PointAndClickTab().prefTab("Point & Click")
            ScrollAndZoomTab().prefTab("Scroll & Zoom")
            MoreGesturesTab().prefTab("More Gestures")
        }
    }
}

// MARK: - Storage

/// Trackpad keys live in two domains (built-in and Bluetooth trackpads) and are mirrored in ByHost globals.
private enum TP {
    static let domains = ["com.apple.AppleMultitouchTrackpad", "com.apple.driver.AppleBluetoothMultitouch.trackpad"]

    /// Multitouch key → NSGlobalDomain ByHost key (`-currentHost`) that System Settings keeps in sync.
    static let byHostMirror: [String: String] = [
        "Clicking": "com.apple.mouse.tapBehavior",
        "TrackpadRightClick": "com.apple.trackpad.enableSecondaryClick",
        "TrackpadCornerSecondaryClick": "com.apple.trackpad.trackpadCornerClickBehavior",
        "TrackpadPinch": "com.apple.trackpad.pinchGesture",
        "TrackpadRotate": "com.apple.trackpad.rotateGesture",
        "TrackpadThreeFingerDrag": "com.apple.trackpad.threeFingerDragGesture",
        "TrackpadThreeFingerTapGesture": "com.apple.trackpad.threeFingerTapGesture",
        "TrackpadTwoFingerDoubleTapGesture": "com.apple.trackpad.twoFingerDoubleTapGesture",
        "TrackpadTwoFingerFromRightEdgeSwipeGesture": "com.apple.trackpad.twoFingerFromRightEdgeSwipeGesture",
    ]

    static func int(_ key: String) -> Int? {
        for domain in domains {
            if let n = Prefs.value(key, domain: domain) as? NSNumber { return n.intValue }
        }
        return nil
    }

    /// Writes `value` to every trackpad domain, keeping the stored type (bool vs. integer) of the existing value.
    static func set(_ key: String, _ value: Int) {
        let existing = domains.lazy.compactMap { Prefs.value(key, domain: $0) }.first
        let isBool = existing.map { CFGetTypeID($0 as CFTypeRef) == CFBooleanGetTypeID() } ?? false
        let stored: Any = isBool ? (value != 0) : value
        for domain in domains { Prefs.set(key, stored, domain: domain) }
        if let mirror = byHostMirror[key] {
            Prefs.set(mirror, stored, domain: Prefs.global, host: .current)
        }
        if key == "Clicking" {
            Prefs.set("com.apple.mouse.tapBehavior", value, domain: Prefs.global, host: .any)
            Prefs.set("com.apple.mouse.tapBehavior", value, domain: Prefs.global, host: .current)
        }
    }

    static let kicks: [Kick] = [.activateSettings]
}

// MARK: - Controls

/// Classic "checkbox + grey caption" row.
private struct CheckRow<Content: View>: View {
    let caption: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            content
            if let caption {
                NoteText(caption).padding(.leading, 20)
            }
        }
    }
}

/// Checkbox bound to a trackpad key (written to both trackpad domains).
private struct TrackpadToggle: View {
    let title: String
    var caption: String? = nil
    let key: String
    var onValue = 1
    var offValue = 0
    var defaultOn = false
    var inverted = false

    @State private var isOn = false
    @State private var loaded = false

    var body: some View {
        CheckRow(caption: caption) {
            Toggle(title, isOn: Binding(
                get: { isOn },
                set: { newValue in
                    isOn = newValue
                    TP.set(key, (inverted ? !newValue : newValue) ? onValue : offValue)
                    Kick.apply(TP.kicks)
                }))
        }
        .onAppear {
            guard !loaded else { return }
            if let v = TP.int(key) {
                let raw = v != offValue && v != 0
                isOn = inverted ? !raw : raw
            } else {
                isOn = defaultOn
            }
            loaded = true
        }
    }
}

/// Checkbox bound to a bool in another domain (e.g. Dock gesture flags).
private struct DomainToggle: View {
    let title: String
    let caption: String?
    let domain: String
    let key: String
    var defaultOn = true
    var kicks: [Kick] = []

    var body: some View {
        CheckRow(caption: caption) {
            DefaultsToggle(title: title, domain: domain, key: key, defaultValue: defaultOn, kicks: kicks)
        }
    }
}

// MARK: - Point & Click

private struct PointAndClickTab: View {
    private static let trackingStops: [Double] = [0, 0.125, 0.25, 0.5, 0.6875, 0.875, 1, 1.5, 2, 2.5, 3]

    private enum Secondary: String, CaseIterable {
        case twoFingers, bottomRight, bottomLeft, off
        var title: String {
            switch self {
            case .twoFingers: return "Click or tap with two fingers"
            case .bottomRight: return "Click in bottom right corner"
            case .bottomLeft: return "Click in bottom left corner"
            case .off: return "Off"
            }
        }
        var values: (right: Int, corner: Int) {
            switch self {
            case .twoFingers: return (1, 0)
            case .bottomRight: return (0, 2)
            case .bottomLeft: return (0, 1)
            case .off: return (0, 0)
            }
        }
    }

    @State private var secondary: Secondary = .twoFingers
    @State private var pressure = 1
    @State private var force = true
    @State private var loaded = false

    var body: some View {
        PrefForm {
            TrackpadToggle(title: "Look up & data detectors", caption: "Tap with three fingers",
                           key: "TrackpadThreeFingerTapGesture", onValue: 2)
                .searchTarget("trackpad.look-up-data-detectors")

            PrefRow("Secondary click:") {
                Picker("", selection: Binding(get: { secondary }, set: setSecondary)) {
                    ForEach(Secondary.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden().fixedSize()
            }
            .searchTarget("trackpad.secondary-click")

            TrackpadToggle(title: "Tap to click", caption: "Tap with one finger", key: "Clicking")
                .searchTarget("trackpad.tap-to-click")

            Divider()

            PrefRow("Click:") {
                Picker("", selection: Binding(get: { pressure }, set: setPressure)) {
                    Text("Light").tag(0)
                    Text("Medium").tag(1)
                    Text("Firm").tag(2)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            .searchTarget("trackpad.click-pressure")

            CheckRow(caption: "Press firmly to look up and preview, with haptic feedback") {
                Toggle("Force Click and haptic feedback", isOn: Binding(get: { force }, set: setForce))
            }
            .searchTarget("trackpad.force-click")

            Divider()

            DefaultsSlider(title: "Tracking speed:", domain: Prefs.global, key: "com.apple.trackpad.scaling",
                           defaultValue: 1,
                           range: 0...Double(Self.trackingStops.count - 1), step: 1,
                           minLabel: "Slow", maxLabel: "Fast",
                           transform: { Self.trackingStops[Int($0.rounded())] },
                           inverseTransform: { v in
                               Double(Self.trackingStops.indices.min { abs(Self.trackingStops[$0] - v) < abs(Self.trackingStops[$1] - v) } ?? 0)
                           },
                           kicks: TP.kicks)
                .searchTarget("trackpad.tracking-speed")

            NoteText("Some trackpad changes take effect after you log out and back in.")
        }
        .onAppear(perform: load)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if (TP.int("TrackpadRightClick") ?? 1) != 0 {
            secondary = .twoFingers
        } else {
            switch TP.int("TrackpadCornerSecondaryClick") ?? 0 {
            case 2: secondary = .bottomRight
            case 1: secondary = .bottomLeft
            default: secondary = .off
            }
        }
        pressure = TP.int("FirstClickThreshold") ?? 1
        let suppressed = (TP.int("ForceSuppressed") ?? 0) != 0
        force = !suppressed
    }

    private func setSecondary(_ value: Secondary) {
        secondary = value
        TP.set("TrackpadRightClick", value.values.right)
        TP.set("TrackpadCornerSecondaryClick", value.values.corner)
        Kick.apply(TP.kicks)
    }

    private func setPressure(_ value: Int) {
        pressure = value
        TP.set("FirstClickThreshold", value)
        TP.set("SecondClickThreshold", value)
        Kick.apply(TP.kicks)
    }

    private func setForce(_ on: Bool) {
        force = on
        TP.set("ForceSuppressed", on ? 0 : 1)
        TP.set("ActuateDetents", on ? 1 : 0)
        Kick.apply(TP.kicks)
    }
}

// MARK: - Scroll & Zoom

private struct ScrollAndZoomTab: View {
    var body: some View {
        PrefForm {
            CheckRow(caption: "Content tracks finger movement. This setting is shared with the mouse.") {
                DefaultsToggle(title: "Scroll direction: Natural", domain: Prefs.global,
                               key: "com.apple.swipescrolldirection", defaultValue: true,
                               kicks: [.notify("SwipeScrollDirectionDidChangeNotification"), .activateSettings])
            }
            .searchTarget("trackpad.scroll-direction")
            TrackpadToggle(title: "Zoom in or out", caption: "Pinch with two fingers", key: "TrackpadPinch", defaultOn: true)
                .searchTarget("trackpad.zoom-in-out")
            TrackpadToggle(title: "Smart zoom", caption: "Double-tap with two fingers",
                           key: "TrackpadTwoFingerDoubleTapGesture", defaultOn: true)
                .searchTarget("trackpad.smart-zoom")
            TrackpadToggle(title: "Rotate", caption: "Rotate with two fingers", key: "TrackpadRotate", defaultOn: true)
                .searchTarget("trackpad.rotate")
            NoteText("Some trackpad changes take effect after you log out and back in.")
        }
    }
}

// MARK: - More Gestures

private struct MoreGesturesTab: View {
    var body: some View {
        PrefForm {
            CheckRow(caption: "Scroll left or right with two fingers") {
                DefaultsToggle(title: "Swipe between pages", domain: Prefs.global,
                               key: "AppleEnableSwipeNavigateWithScrolls", defaultValue: true,
                               kicks: TP.kicks)
            }
            .searchTarget("trackpad.swipe-between-pages")

            SystemSettingsLink(title: "Swipe between full-screen apps",
                               paneID: "com.apple.Trackpad-Settings.extension",
                               detail: "Choose the number of fingers in System Settings.")
                .searchTarget("trackpad.swipe-between-full-screen-apps")

            TrackpadToggle(title: "Notification Center", caption: "Swipe left from the right edge with two fingers",
                           key: "TrackpadTwoFingerFromRightEdgeSwipeGesture", onValue: 3, defaultOn: true)
                .searchTarget("trackpad.notification-center-gesture")

            DomainToggle(title: "Mission Control", caption: "Swipe up with three or four fingers",
                         domain: "com.apple.dock", key: "showMissionControlGestureEnabled", kicks: [.dock])
                .searchTarget("trackpad.mission-control-gesture")
            DomainToggle(title: "App Exposé", caption: "Swipe down with three or four fingers",
                         domain: "com.apple.dock", key: "showAppExposeGestureEnabled", kicks: [.dock])
                .searchTarget("trackpad.app-expose")
            Group {
                if #available(macOS 26, *) {
                    SystemSettingsLink(title: "Apps (Launchpad)",
                                       paneID: "com.apple.Trackpad-Settings.extension",
                                       detail: "Pinch with thumb and three fingers. Set this gesture in System Settings.")
                } else {
                    DomainToggle(title: "Launchpad", caption: "Pinch with thumb and three fingers",
                                 domain: "com.apple.dock", key: "showLaunchpadGestureEnabled", kicks: [.dock])
                }
            }
            .searchTarget("trackpad.launchpad-gesture")
            DomainToggle(title: "Show Desktop", caption: "Spread with thumb and three fingers",
                         domain: "com.apple.dock", key: "showDesktopGestureEnabled", kicks: [.dock])
                .searchTarget("trackpad.show-desktop")

            Divider()

            TrackpadToggle(title: "Three-finger drag", caption: "Move windows and items by dragging with three fingers",
                           key: "TrackpadThreeFingerDrag")
                .searchTarget("trackpad.three-finger-drag")
            NoteText("Some trackpad changes take effect after you log out and back in.")
        }
    }
}
