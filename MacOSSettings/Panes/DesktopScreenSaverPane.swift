import SwiftUI
import AppKit
import ImageIO

struct DesktopScreenSaverPane: View {
    var body: some View {
        PrefTabView {
            DesktopTab()
                .prefTab("Desktop")
            ScreenSaverTab()
                .prefTab("Screen Saver")
        }
    }
}

// MARK: - Thumbnails

private enum Thumbnails {
    private static let cache = NSCache<NSURL, NSImage>()

    /// Decodes a small thumbnail off the main thread. Large HEIC wallpapers are never decoded at full size.
    static func image(for url: URL, maxPixel: Int) async -> NSImage? {
        if let hit = cache.object(forKey: url as NSURL) { return hit }
        let image: NSImage? = await Task.detached(priority: .utility) {
            // Prefer the small thumbnail Apple ships next to the system pictures.
            let candidates = [thumbnailURL(for: url), url].compactMap { $0 }
            for candidate in candidates {
                guard let source = CGImageSourceCreateWithURL(candidate as CFURL, nil) else { continue }
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: maxPixel,
                ]
                if let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                    return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
                }
            }
            return nil
        }.value
        if let image { cache.setObject(image, forKey: url as NSURL) }
        return image
    }

    private static func thumbnailURL(for url: URL) -> URL? {
        guard url.path.hasPrefix("/System/Library/Desktop Pictures/") else { return nil }
        let candidate = URL(fileURLWithPath: "/System/Library/Desktop Pictures/.thumbnails")
            .appendingPathComponent(url.deletingPathExtension().lastPathComponent + ".heic")
        return FileManager.default.fileExists(atPath: candidate.path) ? candidate : nil
    }
}

private struct ThumbnailView: View {
    let url: URL
    var maxPixel: Int = 200
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            Rectangle().fill(Color.primary.opacity(0.08))
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            }
        }
        .task(id: url) { image = await Thumbnails.image(for: url, maxPixel: maxPixel) }
    }
}

// MARK: - Desktop

private enum Scaling: String, CaseIterable {
    case fill = "Fill Screen"
    case fit = "Fit to Screen"
    case stretch = "Stretch to Fill Screen"
    case center = "Center"

    var options: [NSWorkspace.DesktopImageOptionKey: Any] {
        switch self {
        case .fill: return [.imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue, .allowClipping: true]
        case .fit: return [.imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue, .allowClipping: false]
        case .stretch: return [.imageScaling: NSImageScaling.scaleAxesIndependently.rawValue, .allowClipping: true]
        case .center: return [.imageScaling: NSImageScaling.scaleNone.rawValue, .allowClipping: false]
        }
    }

    static func current(for screen: NSScreen) -> Scaling {
        let opts = NSWorkspace.shared.desktopImageOptions(for: screen) ?? [:]
        let raw = (opts[.imageScaling] as? NSNumber)?.uintValue
        let clip = (opts[.allowClipping] as? NSNumber)?.boolValue ?? true
        switch raw.flatMap(NSImageScaling.init(rawValue:)) {
        case .scaleAxesIndependently: return .stretch
        case .scaleNone: return .center
        case .scaleProportionallyUpOrDown: return clip ? .fill : .fit
        default: return .fill
        }
    }
}

private struct DesktopTab: View {
    nonisolated private static let systemFolder = URL(fileURLWithPath: "/System/Library/Desktop Pictures")

    @State private var screens: [NSScreen] = NSScreen.screens
    @State private var screenIndex = 0
    @State private var currentURL: URL?
    @State private var scaling: Scaling = .fill
    @State private var folder = DesktopTab.systemFolder
    @State private var pictures: [URL] = []
    @State private var loadingPictures = true

    private var screen: NSScreen? { screens.indices.contains(screenIndex) ? screens[screenIndex] : nil }
    private let columns = [GridItem(.adaptive(minimum: 84, maximum: 84), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 16) {
                preview
                VStack(alignment: .leading, spacing: 10) {
                    if screens.count > 1 {
                        Picker("Display:", selection: $screenIndex) {
                            ForEach(screens.indices, id: \.self) { Text(screens[$0].localizedName).tag($0) }
                        }
                        .fixedSize()
                        .searchTarget("desktop.display-picker")
                    }
                    Text(currentURL?.deletingPathExtension().lastPathComponent ?? "No picture")
                        .font(.headline)
                        .lineLimit(1)
                    Text(currentURL?.deletingLastPathComponent().path ?? "")
                        .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                    Picker("Scaling:", selection: Binding(get: { scaling }, set: setScaling)) {
                        ForEach(Scaling.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .fixedSize()
                    .disabled(currentURL == nil)
                    .searchTarget("desktop.scaling")
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 140)

            HStack {
                Text(folder == Self.systemFolder ? "Apple Desktop Pictures" : folder.lastPathComponent)
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if folder != Self.systemFolder {
                    Button("Apple Pictures") { setFolder(Self.systemFolder) }.controlSize(.small)
                        .searchTarget("desktop.apple-pictures")
                }
                Button("Choose Folder…") { chooseFolder() }.controlSize(.small)
                    .searchTarget("desktop.choose-folder")
                Button("Choose Picture…") { choosePicture() }.controlSize(.small)
                    .searchTarget("desktop.choose-picture")
            }

            ScrollView {
                if loadingPictures {
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(.top, 30)
                } else if pictures.isEmpty {
                    Text("No pictures found in this folder.")
                        .foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 30)
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                        ForEach(pictures, id: \.self) { url in
                            ThumbnailView(url: url)
                                .frame(width: 84, height: 52)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                .overlay(RoundedRectangle(cornerRadius: 4)
                                    .strokeBorder(url == currentURL ? Color.accentColor : .clear, lineWidth: 2.5))
                                .help(url.deletingPathExtension().lastPathComponent)
                                .onTapGesture { apply(url) }
                        }
                    }
                    .padding(4)
                }
            }
            .frame(height: 150)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.04)))
            .searchTarget("desktop.wallpaper-picture")

            if folder == Self.systemFolder {
                HStack {
                    NoteText("Dynamic and downloadable wallpapers aren’t listed here. Choose them in System Settings.")
                    Spacer()
                    Button("Open System Settings…") { DeepLink.open("com.apple.Wallpaper-Settings.extension") }
                        .controlSize(.small)
                }
            }
        }
        .padding(12)
        .onAppear(perform: load)
        .onChange(of: screenIndex) { _, _ in readCurrent() }
    }

    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.85))
            if let currentURL {
                ThumbnailView(url: currentURL, maxPixel: 400)
                    .aspectRatio(16.0 / 10.0, contentMode: .fit)
            }
        }
        .frame(width: 208, height: 130)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.primary.opacity(0.25)))
    }

    private func load() {
        screens = NSScreen.screens
        readCurrent()
        reloadPictures()
    }

    private func readCurrent() {
        guard let screen else { return }
        currentURL = NSWorkspace.shared.desktopImageURL(for: screen)
        scaling = Scaling.current(for: screen)
    }

    private func reloadPictures() {
        let folder = folder
        loadingPictures = true
        Task {
            let urls = await Task.detached(priority: .utility) { Self.pictures(in: folder) }.value
            guard folder == self.folder else { return }
            pictures = urls
            loadingPictures = false
        }
    }

    nonisolated private static func pictures(in folder: URL) -> [URL] {
        let fm = FileManager.default
        var urls: [URL] = []
        let allowed: Set<String> = folder == systemFolder ? ["heic"] : ["heic", "jpg", "jpeg", "png", "tiff", "tif", "gif", "bmp"]
        func scan(_ dir: URL) {
            let items = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil,
                                                      options: [.skipsHiddenFiles])) ?? []
            urls += items.filter { allowed.contains($0.pathExtension.lowercased()) }
        }
        scan(folder)
        urls.sort { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        if folder == systemFolder {
            // Solid colors are plain PNGs inside a sub folder.
            let solid = folder.appendingPathComponent("Solid Colors")
            let items = (try? fm.contentsOfDirectory(at: solid, includingPropertiesForKeys: nil,
                                                      options: [.skipsHiddenFiles])) ?? []
            urls += items.filter { $0.pathExtension.lowercased() == "png" }
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        }
        return urls
    }

    private func setFolder(_ url: URL) {
        folder = url
        reloadPictures()
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Choose"
        panel.directoryURL = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
        if panel.runModal() == .OK, let url = panel.url { setFolder(url) }
    }

    private func choosePicture() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image]
        panel.directoryURL = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
        if panel.runModal() == .OK, let url = panel.url { apply(url) }
    }

    private func apply(_ url: URL) {
        guard let screen else { return }
        do {
            try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: scaling.options)
            currentURL = url
        } catch {
            AppModel.shared.showError("Couldn’t set the desktop picture:\n\(error.localizedDescription)")
        }
    }

    private func setScaling(_ value: Scaling) {
        scaling = value
        if let currentURL { apply(currentURL) }
    }
}

// MARK: - Screen Saver

private struct SaverModule: Identifiable, Hashable {
    let name: String
    let path: String
    var id: String { path }
}

private struct ScreenSaverTab: View {
    private let domain = "com.apple.screensaver"

    @State private var modules: [SaverModule] = []
    @State private var selectedPath: String?
    @State private var idleTime = 0
    @State private var showClock = false

    private static let delays: [(Int, String)] = [
        (60, "1 Minute"), (120, "2 Minutes"), (300, "5 Minutes"), (600, "10 Minutes"),
        (1200, "20 Minutes"), (1800, "30 Minutes"), (3600, "1 Hour"), (0, "Never"),
    ]

    private static func customDelayTitle(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) Seconds" }
        let minutes = seconds / 60
        return seconds % 60 == 0 ? "\(minutes) \(minutes == 1 ? "Minute" : "Minutes")" : "\(seconds) Seconds"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(modules) { module in
                        HStack(spacing: 8) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: module.path))
                                .resizable().frame(width: 20, height: 20)
                            Text(module.name)
                            Spacer()
                        }
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .foregroundStyle(module.path == selectedPath ? Color.white : Color.primary)
                        .background(module.path == selectedPath ? Color.accentColor : Color.clear)
                        .contentShape(Rectangle())
                        .onTapGesture { select(module) }
                    }
                }
            }
            .frame(height: 190)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.04)))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.2)))
            .searchTarget("desktop.screen-saver-choice")

            PrefForm {
                Picker("Start after:", selection: Binding(get: { idleTime }, set: setIdle)) {
                    ForEach(Self.delays, id: \.0) { Text($0.1).tag($0.0) }
                    if !Self.delays.contains(where: { $0.0 == idleTime }) {
                        Text(Self.customDelayTitle(idleTime)).tag(idleTime)
                    }
                }
                .fixedSize()
                .searchTarget("desktop.screen-saver-start-after")

                Toggle("Show with clock", isOn: Binding(get: { showClock }, set: setClock))
                    .searchTarget("desktop.screen-saver-clock")
            }

            HStack {
                NoteText("Preview runs the screen saver that is currently active. If your choice doesn’t take effect, choose the screen saver in System Settings.")
                Spacer()
                Button("Open System Settings…") { DeepLink.open("com.apple.Wallpaper-Settings.extension") }
                    .controlSize(.small)
                Button("Preview") { startPreview() }
                    .controlSize(.small)
                    .searchTarget("desktop.screen-saver-preview")
            }
        }
        .padding(12)
        .onAppear(perform: load)
    }

    private func load() {
        modules = Self.discoverModules()
        let dict = Prefs.value("moduleDict", domain: domain, host: .current) as? [String: Any]
        selectedPath = dict?["path"] as? String
        if selectedPath == nil, let name = dict?["moduleName"] as? String {
            selectedPath = modules.first { $0.name == name }?.path
        }
        idleTime = Prefs.get("idleTime", domain: domain, host: .current, default: 0)
        showClock = Prefs.bool("showClock", domain: domain, host: .current)
    }

    private static func discoverModules() -> [SaverModule] {
        let fm = FileManager.default
        var result: [SaverModule] = []

        // ExtensionKit based savers (macOS 14+).
        let extensionDir = URL(fileURLWithPath: "/System/Library/ExtensionKit/Extensions")
        for url in (try? fm.contentsOfDirectory(at: extensionDir, includingPropertiesForKeys: nil)) ?? []
        where url.pathExtension == "appex" {
            guard let bundle = Bundle(url: url),
                  let ext = bundle.infoDictionary?["NSExtension"] as? [String: Any],
                  ext["NSExtensionPointIdentifier"] as? String == "com.apple.screensaver" else { continue }
            let name = bundle.infoDictionary?["CFBundleDisplayName"] as? String
                ?? bundle.infoDictionary?["CFBundleName"] as? String
                ?? url.deletingPathExtension().lastPathComponent
            result.append(SaverModule(name: name, path: url.path))
        }

        // Classic .saver bundles.
        let dirs = ["/System/Library/Screen Savers", "/Library/Screen Savers",
                    NSHomeDirectory() + "/Library/Screen Savers"]
        for dir in dirs {
            for item in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where item.hasSuffix(".saver") {
                result.append(SaverModule(name: (item as NSString).deletingPathExtension, path: dir + "/" + item))
            }
        }
        return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func select(_ module: SaverModule) {
        selectedPath = module.path
        let dict: [String: Any] = ["moduleName": module.name, "path": module.path, "type": 0]
        Prefs.set("moduleDict", dict, domain: domain, host: .current)
    }

    private func setIdle(_ seconds: Int) {
        idleTime = seconds
        Prefs.set("idleTime", seconds, domain: domain, host: .current)
    }

    private func setClock(_ on: Bool) {
        showClock = on
        Prefs.set("showClock", on, domain: domain, host: .current)
    }

    private func startPreview() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app"))
    }
}
