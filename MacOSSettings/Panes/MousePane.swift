import SwiftUI

struct MousePane: View {
    private static let trackingStops: [Double] = [0, 0.125, 0.3125, 0.5, 0.6875, 0.875, 1, 1.5, 2, 3]
    private static let scrollStops: [Double] = [0, 0.125, 0.25, 0.5, 0.75, 1, 1.5, 2, 3]
    /// Seconds allowed between clicks of a double-click, slow (generous) → fast (strict).
    private static let doubleClickStops: [Double] = [5, 2.5, 1.5, 1, 0.75, 0.5, 0.35, 0.25, 0.15]

    private static func nearest(_ stops: [Double], _ value: Double) -> Double {
        Double(stops.indices.min { abs(stops[$0] - value) < abs(stops[$1] - value) } ?? 0)
    }

    private static let mouseDomains = ["com.apple.driver.AppleBluetoothMultitouch.mouse", "com.apple.AppleMultitouchMouse"]

    @State private var secondaryClick = "OneButton"
    @State private var loaded = false

    var body: some View {
        PrefForm {
            DefaultsSlider(title: "Tracking speed:", domain: Prefs.global, key: "com.apple.mouse.scaling", defaultValue: 0.6875,
                           range: 0...Double(Self.trackingStops.count - 1), step: 1,
                           minLabel: "Slow", maxLabel: "Fast",
                           transform: { Self.trackingStops[Int($0.rounded())] },
                           inverseTransform: { Self.nearest(Self.trackingStops, $0) },
                           kicks: [.activateSettings])
            .searchTarget("mouse.tracking-speed")

            DefaultsSlider(title: "Scrolling speed:", domain: Prefs.global, key: "com.apple.scrollwheel.scaling", defaultValue: 0.6875,
                           range: 0...Double(Self.scrollStops.count - 1), step: 1,
                           minLabel: "Slow", maxLabel: "Fast",
                           transform: { Self.scrollStops[Int($0.rounded())] },
                           inverseTransform: { Self.nearest(Self.scrollStops, $0) },
                           kicks: [.activateSettings])
            .searchTarget("mouse.scrolling-speed")

            DefaultsSlider(title: "Double-click speed:", domain: Prefs.global, key: "com.apple.mouse.doubleClickThreshold", defaultValue: 0.5,
                           range: 0...Double(Self.doubleClickStops.count - 1), step: 1,
                           minLabel: "Slow", maxLabel: "Fast",
                           transform: { Self.doubleClickStops[Int($0.rounded())] },
                           inverseTransform: { Self.nearest(Self.doubleClickStops, $0) },
                           kicks: [.activateSettings])
            .searchTarget("mouse.double-click-speed")

            Divider()

            PrefRow("Scroll direction:") {
                VStack(alignment: .leading, spacing: 4) {
                    DefaultsToggle(title: "Natural", domain: Prefs.global, key: "com.apple.swipescrolldirection",
                                   defaultValue: true,
                                   kicks: [.notify("SwipeScrollDirectionDidChangeNotification"), .activateSettings])
                    NoteText("Content tracks finger movement. This setting is shared with the trackpad.")
                }
            }
            .searchTarget("mouse.scroll-direction")

            Picker("Secondary click:", selection: Binding(get: { secondaryClick }, set: setSecondaryClick)) {
                Text("Off").tag("OneButton")
                Text("Click on right side").tag("TwoButton")
            }
            .fixedSize()
            .searchTarget("mouse.secondary-click")
            PrefRow("") { NoteText("Applies to Apple Magic Mouse and compatible mice.") }
        }
        .onAppear {
            guard !loaded else { return }
            let stored = Prefs.value("MouseButtonMode", domain: Self.mouseDomains[0]) as? String
            secondaryClick = stored == "TwoButton" ? "TwoButton" : "OneButton"
            loaded = true
        }
    }

    private func setSecondaryClick(_ mode: String) {
        secondaryClick = mode
        for domain in Self.mouseDomains { Prefs.set("MouseButtonMode", mode, domain: domain) }
        Kick.apply([.activateSettings])
    }
}
