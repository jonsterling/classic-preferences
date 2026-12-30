import SwiftUI

extension FocusedValues {
    @Entry var focusPreferencesSearch: FocusState<Bool>.Binding?
}

@main
struct MacOSSettingsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let model = AppModel.shared
    @FocusedValue(\.focusPreferencesSearch) private var focusSearch

    var body: some Scene {
        Window("System Preferences", id: "main") {
            MainView(model: model)
        }
        .windowResizability(.contentSize)
        .windowToolbarStyle(.expanded)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .pasteboard) {
                Divider()
                Button("Search") { focusSearch?.wrappedValue = true }
                    .keyboardShortcut("f", modifiers: .command)
                    .disabled(focusSearch == nil)
            }
            CommandGroup(before: .toolbar) {
                Button("Back") { model.goBack() }
                    .keyboardShortcut("[", modifiers: .command)
                    .disabled(!model.canGoBack)
                Button("Forward") { model.goForward() }
                    .keyboardShortcut("]", modifiers: .command)
                    .disabled(!model.canGoForward)
                Button("Show All Preferences") { model.showAll() }
                    .keyboardShortcut("l", modifiers: .command)
                Divider()
                Menu("Preferences") {
                    ForEach(PaneRegistry.all.sorted { $0.title < $1.title }) { pane in
                        Button(pane.title) { model.open(pane.id) }
                    }
                }
                Divider()
            }
            CommandGroup(replacing: .help) {
                Button("Welcome Guide…") { model.showWelcome = true }
            }
        }

        Settings {
            AppSettingsView()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// With a global shortcut on, closing the window leaves the app running so the shortcut keeps working.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !AppSettings.shared.keepsRunningInBackground
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if UserDefaults.standard.string(forKey: "snapshot") == nil {
            AppSettings.shared.activate()
        }
        SettingsSearch.shared.prepareIndex()
        Snapshotter.runIfRequested()
    }
}
