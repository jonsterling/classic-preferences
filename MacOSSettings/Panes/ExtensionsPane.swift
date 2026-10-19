import SwiftUI

// MARK: - Model

private struct ExtensionItem: Identifiable, Hashable {
    let id: String
    var version = ""
    /// First column of `pluginkit -m` output: "+" elected to use, "-" elected to ignore, " " no election.
    var election: Character = " "
    var path = ""
    var sdk = ""
    var parentBundle = ""
    var displayName = ""
    var parentName = ""

    var isApple: Bool { id.hasPrefix("com.apple.") || path.hasPrefix("/System/") }

    /// Checkbox state. Without an explicit election, Apple extensions run by default; third-party ones don't.
    var isEnabled: Bool {
        switch election {
        case "+": return true
        case "-": return false
        default: return isApple
        }
    }

    var title: String { displayName.isEmpty ? id : displayName }
    var subtitle: String { parentName.isEmpty || parentName == displayName ? id : parentName }
    var iconPath: String {
        if !parentBundle.isEmpty { return parentBundle }
        // …/Foo.app/Contents/PlugIns/Bar.appex → Foo.app
        if let range = path.range(of: ".app/") { return String(path[..<range.lowerBound]) + ".app" }
        return path
    }
}

private enum ExtensionGroup: String, CaseIterable, Identifiable {
    case all = "All", actions = "Actions", finder = "Finder", share = "Share Menu", quickLook = "Quick Look",
         photos = "Photos Editing", fileProviders = "File Providers", other = "Other"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .all: return "puzzlepiece.extension"
        case .actions: return "bolt.fill"
        case .finder: return "face.smiling"
        case .share: return "square.and.arrow.up"
        case .quickLook: return "eye"
        case .photos: return "photo"
        case .fileProviders: return "externaldrive.badge.icloud"
        case .other: return "ellipsis.circle"
        }
    }

    private static let points: [ExtensionGroup: Set<String>] = [
        .actions: ["com.apple.ui-services", "com.apple.services", "com.apple.Automator.action"],
        .finder: ["com.apple.FinderSync"],
        .share: ["com.apple.share-services"],
        .quickLook: ["com.apple.quicklook.preview", "com.apple.quicklook.thumbnail"],
        .photos: ["com.apple.photo-editing"],
        .fileProviders: ["com.apple.fileprovider-nonui", "com.apple.fileprovider-actionsui"],
    ]

    static func group(for sdk: String) -> ExtensionGroup {
        points.first { $0.value.contains(sdk) }?.key ?? .other
    }
}

private enum PluginKit {
    static let path = "/usr/bin/pluginkit"

    static func load() async -> [ExtensionItem] {
        guard FileManager.default.isExecutableFile(atPath: path) else { return [] }
        let result = await Shell.runAsync(path, ["-mAvv"])
        return parse(result.out)
    }

    /// Parses `pluginkit -mAvv`: a header line per plug-in (`+    id(version)`) followed by tab-indented `Key = value` lines.
    static func parse(_ text: String) -> [ExtensionItem] {
        var items: [ExtensionItem] = []
        var seen = Set<String>()
        var current: ExtensionItem?

        func finish() {
            if let item = current, !seen.contains(item.id) {
                seen.insert(item.id)
                items.append(item)
            }
            current = nil
        }

        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            if line.hasPrefix("\t") {
                guard current != nil, let eq = line.range(of: " = ") else { continue }
                let key = line[..<eq.lowerBound].trimmingCharacters(in: .whitespaces)
                let value = line[eq.upperBound...].trimmingCharacters(in: .whitespaces)
                switch key {
                case "Path": current?.path = value
                case "SDK": current?.sdk = value
                case "Parent Bundle": current?.parentBundle = value
                case "Display Name": current?.displayName = value
                case "Parent Name": current?.parentName = value
                default: break
                }
            } else {
                finish()
                guard let first = line.first else { continue }
                let election: Character = "+-!=?".contains(first) ? first : " "
                let body = line.dropFirst().trimmingCharacters(in: .whitespaces)
                guard let paren = body.firstIndex(of: "("), paren != body.startIndex else { continue }
                var item = ExtensionItem(id: String(body[..<paren]))
                item.election = election
                item.version = String(body[body.index(after: paren)...].dropLast())
                current = item
            }
        }
        finish()
        return items
    }

    static func setEnabled(_ id: String, _ enabled: Bool) async -> ShellResult {
        await Shell.runAsync(path, ["-e", enabled ? "use" : "ignore", "-i", id])
    }
}

// MARK: - Pane

struct ExtensionsPane: View {
    @State private var items: [ExtensionItem]?
    @State private var group: ExtensionGroup = .all
    @State private var showApple = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                List(ExtensionGroup.allCases, selection: Binding(get: { group }, set: { group = $0 ?? .all })) { g in
                    Label(g.rawValue, systemImage: g.symbol).tag(g)
                }
                .frame(width: 170)
                .searchTarget("extensions.actions", bookmarkable: false)
                .searchTarget("extensions.finder", bookmarkable: false)
                .searchTarget("extensions.share-menu", bookmarkable: false)
                .searchTarget("extensions.quick-look", bookmarkable: false)
                .searchTarget("extensions.photos-editing", bookmarkable: false)
                .searchTarget("extensions.file-providers", bookmarkable: false)
                .searchTarget("extensions.other", bookmarkable: false)

                Group {
                    if let items {
                        let shown = visible(items)
                        if shown.isEmpty {
                            VStack(spacing: 6) {
                                Text("No extensions").font(.system(size: 12, weight: .medium))
                                if !showApple && group == .all || group == .other && !showApple {
                                    NoteText("Turn on “Show Apple extensions” to list built-in ones.")
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            List(shown) { item in
                                row(item)
                            }
                        }
                    } else {
                        ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .frame(height: 360)

            HStack {
                Toggle("Show Apple extensions", isOn: $showApple)
                    .searchTarget("extensions.show-apple-extensions")
                Spacer()
                Button("Refresh") { Task { await reload() } }.controlSize(.small)
                    .searchTarget("extensions.refresh")
            }
            NoteText("Extensions add features to other apps. Turn one off to stop it from running.")
        }
        .task { await reload() }
    }

    private func visible(_ items: [ExtensionItem]) -> [ExtensionItem] {
        let filtered = items.filter { item in
            let itemGroup = ExtensionGroup.group(for: item.sdk)
            switch group {
            case .all: return showApple || !item.isApple
            case .other: return itemGroup == .other && (showApple || !item.isApple)
            default: return itemGroup == group
            }
        }
        return filtered.sorted {
            $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }
    }

    private func row(_ item: ExtensionItem) -> some View {
        HStack(spacing: 8) {
            Toggle("", isOn: Binding(get: { item.isEnabled }, set: { toggle(item, $0) }))
                .labelsHidden()
                .searchTarget("extensions.enable-extension", bookmarkable: false)
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.iconPath))
                .resizable().frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).lineLimit(1)
                Text(item.subtitle).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .help(item.id)
    }

    private func toggle(_ item: ExtensionItem, _ enabled: Bool) {
        // Optimistic update so the checkbox responds immediately.
        if let index = items?.firstIndex(where: { $0.id == item.id }) {
            items?[index].election = enabled ? "+" : "-"
        }
        Task {
            let result = await PluginKit.setEnabled(item.id, enabled)
            if !result.ok {
                AppModel.shared.showError("Couldn’t change “\(item.title)”:\n\(result.err)")
            }
            await reload()
        }
    }

    private func reload() async {
        items = await PluginKit.load()
    }
}
