import SwiftUI

@main
struct MacOSSettingsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let model = AppModel.shared

    var body: some Scene {
        Window("System Preferences", id: "main") {
            MainView(model: model)
        }
        .windowResizability(.contentSize)
        .windowToolbarStyle(.unified(showsTitle: true))
        .commands {
            CommandGroup(replacing: .newItem) {}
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
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Snapshotter.runIfRequested()
    }
}
