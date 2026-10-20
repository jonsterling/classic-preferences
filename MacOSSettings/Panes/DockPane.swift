import SwiftUI

struct DockPane: View {
    private let dock = "com.apple.dock"
    @State private var magnification = Prefs.bool("magnification", domain: "com.apple.dock")
    @State private var menuBarHiding = PrivateAPI.menuBarHiding

    var body: some View {
        PrefForm {
            DefaultsSlider(title: "Size:", domain: dock, key: "tilesize", defaultValue: 48, range: 16...128,
                           minLabel: "Small", maxLabel: "Large", storeAsInt: true, kicks: [.dock])
                .searchTarget("dock.size")

            LabeledContent("Magnification:") {
                VStack(alignment: .leading, spacing: 4) {
                    DefaultsToggle(title: "", domain: dock, key: "magnification", kicks: [.dock]) { magnification = $0 }
                        .labelsHidden()
                    DefaultsSlider(title: "", domain: dock, key: "largesize", defaultValue: 64, range: 16...128,
                                   minLabel: "Min", maxLabel: "Max", storeAsInt: true, kicks: [.dock])
                        .labelsHidden()
                        .disabled(!magnification)
                }
            }
            .searchTarget("dock.magnification")

            DefaultsPicker(title: "Position on screen:", domain: dock, key: "orientation", defaultValue: "bottom",
                           options: [("left", "Left"), ("bottom", "Bottom"), ("right", "Right")],
                           style: .radioHorizontal, kicks: [.dock])
                .searchTarget("dock.position")

            DefaultsPicker(title: "Minimize windows using:", domain: dock, key: "mineffect", defaultValue: "genie",
                           options: [("genie", "Genie effect"), ("scale", "Scale effect"), ("suck", "Suck effect")],
                           kicks: [.dock])
                .searchTarget("dock.minimize-effect")

            DefaultsPicker(title: "Double-click a window’s title bar to:", domain: Prefs.global, key: "AppleActionOnDoubleClick",
                           defaultValue: "Fill",
                           options: [("Fill", "Fill"), ("Maximize", "Zoom"), ("Minimize", "Minimize"), ("None", "Do Nothing")])
                .searchTarget("dock.double-click-title-bar")

            Section {
                DefaultsToggle(title: "Minimize windows into application icon", domain: dock, key: "minimize-to-application", kicks: [.dock])
                    .searchTarget("dock.minimize-to-application")
                DefaultsToggle(title: "Animate opening applications", domain: dock, key: "launchanim", defaultValue: true, kicks: [.dock])
                    .searchTarget("dock.animate-opening")
                DefaultsToggle(title: "Automatically hide and show the Dock", domain: dock, key: "autohide", kicks: [.dock])
                    .searchTarget("dock.autohide")
                DefaultsToggle(title: "Show indicators for open applications", domain: dock, key: "show-process-indicators", defaultValue: true, kicks: [.dock])
                    .searchTarget("dock.show-indicators")
                DefaultsToggle(title: "Show suggested and recent apps in Dock", domain: dock, key: "show-recents", defaultValue: true, kicks: [.dock])
                    .searchTarget("dock.show-recents")
            }

            Divider()

            Picker("Automatically hide and show the menu bar:", selection: Binding(
                get: { menuBarHiding },
                set: { menuBarHiding = $0; PrivateAPI.setMenuBarHiding($0) }
            )) {
                ForEach(PrivateAPI.MenuBarHiding.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .fixedSize()
            .searchTarget("dock.menu-bar-autohide")
        }
    }
}
