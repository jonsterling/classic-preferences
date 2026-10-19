import AppKit

/// Development aid: `"System Preferences Classic" -snapshot <dir> [-panes grid,general,dock]`
/// renders the icon grid and each pane (or only the listed ones) of our own window to PNG files,
/// then quits. Uses `cacheDisplay`, so no Screen Recording permission is needed.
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
                if let id { AppModel.shared.open(id) } else { AppModel.shared.showAll() }
                // Give async loaders (.task) time to finish.
                try? await Task.sleep(for: .seconds(id == nil ? 0.5 : 2.5))
                capture(to: directory.appendingPathComponent("\(id ?? "grid").png"))
            }
            NSApp.terminate(nil)
        }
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
