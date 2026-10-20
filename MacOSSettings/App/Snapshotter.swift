import AppKit
import SwiftUI

/// Development aid: `"Preferences" -snapshot <dir> [-panes grid,general,dock]`
/// renders the icon grid and each pane (or only the listed ones) of our own window to PNG files,
/// then quits. Items can also be `search:<query>` (types into the search field), `setting:<catalog id>`
/// (opens a search result), `ask:<query>` (searches, then lets Apple Intelligence pick), `bookmarks` (the
/// bookmarks popover), `settings` (the Settings window) or `welcome1`…`welcome3` (welcome guide pages). `-Bookmarks '(id, id)'` presets bookmarks without changing the saved ones. Uses `cacheDisplay`, so no Screen Recording permission is needed.
/// (User-defaults style arguments are used because bare path arguments make AppKit treat the
/// launch as "open these documents" and skip creating the main window.)
@MainActor
enum Snapshotter {
    static func runIfRequested() {
        guard let path = UserDefaults.standard.string(forKey: "snapshot") else { return }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let requested = (UserDefaults.standard.string(forKey: "panes") ?? "")
            .split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
        let ids: [String?] = requested.isEmpty
            ? [nil] + PaneRegistry.all.map(\.id)
            : requested.map { $0 == "grid" ? nil : $0 }

        Task {
            try? await Task.sleep(for: .seconds(1))
            for id in ids {
                let model = AppModel.shared
                var wait = 2.5 // Give async loaders (.task) time to finish.
                if let id, let query = id.dropPrefix("search:") {
                    model.showAll()
                    model.searchText = query
                    wait = 1
                } else if let id, let query = id.dropPrefix("ask:") {
                    model.showAll()
                    model.searchText = query
                    try? await Task.sleep(for: .seconds(1))
                    SettingsSearch.shared.activate(.ask)
                    wait = 6
                } else if let id, let setting = id.dropPrefix("setting:") {
                    if let index = SettingsSearch.shared.catalog?.index(of: setting) { model.open(setting: index) }
                    // While the control is spotlighted; `-settingWait` for panes that load slowly.
                    wait = UserDefaults.standard.object(forKey: "settingWait") as? Double ?? 1.2
                } else if let id, let page = id.dropPrefix("welcome").flatMap(Int.init),
                          let welcomePage = WelcomeView.Page(rawValue: page - 1) {
                    renderOffscreen(WelcomeView(page: welcomePage), to: directory.appendingPathComponent("\(id).png"))
                    continue
                } else if id == "settings" {
                    renderOffscreen(AppSettingsView(), to: directory.appendingPathComponent("settings.png"))
                    continue
                } else if id == "close" {
                    // Closes the main window, then reopens it the way the global shortcut does.
                    AppActivation.mainWindow?.performClose(nil)
                    try? await Task.sleep(for: .seconds(1))
                    NSLog("snapshot: after close, main window visible: \(AppActivation.mainWindow != nil)")
                    AppActivation.show(pane: "sound", tab: "Output")
                    wait = 1.5
                } else if id == "bookmarks" {
                    // The popover is its own window; render its content offscreen instead.
                    renderOffscreen(BookmarksView(), to: directory.appendingPathComponent("bookmarks.png"))
                    continue
                } else if let id {
                    model.open(id)
                } else {
                    model.showAll()
                    wait = 0.5
                }
                try? await Task.sleep(for: .seconds(wait))
                let name = (id ?? "grid").map { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" ? $0 : "_" }
                capture(to: directory.appendingPathComponent(String(name) + ".png"))
            }
            NSApp.terminate(nil)
        }
    }

    private static func renderOffscreen<V: View>(_ view: V, to url: URL) {
        let host = NSHostingView(rootView: view.padding(1).background(Color(nsColor: .windowBackgroundColor)))
        let size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(origin: CGPoint(x: -10_000, y: -10_000), size: size),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSApp.effectiveAppearance
        window.contentView = host
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        window.orderOut(nil)
    }

    private static func capture(to url: URL) {
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }),
              let content = window.contentView else {
            NSLog("snapshot: no window")
            return
        }
        // The theme frame includes the title bar / toolbar.
        let view = content.superview ?? content
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)

        // cacheDisplay leaves the window background transparent; composite onto it.
        let size = view.bounds.size
        guard let output = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: rep.pixelsWide, pixelsHigh: rep.pixelsHigh,
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        output.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: output)
        window.effectiveAppearance.performAsCurrentDrawingAppearance {
            NSColor.windowBackgroundColor.setFill()
            NSRect(origin: .zero, size: size).fill()
        }
        rep.draw(in: NSRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        do {
            try output.representation(using: .png, properties: [:])?.write(to: url)
        } catch {
            NSLog("snapshot failed: \(error)")
        }
    }
}

private extension String {
    func dropPrefix(_ prefix: String) -> String? {
        hasPrefix(prefix) ? String(dropFirst(prefix.count)) : nil
    }
}
