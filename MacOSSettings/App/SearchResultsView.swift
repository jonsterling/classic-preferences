import SwiftUI
import AppKit

/// The classic search dropdown under the toolbar search field: matching settings with their location, and an
/// "Ask" row for questions when Apple Intelligence is available. ↑/↓ move the selection, Return opens it.
struct SearchResultsView: View {
    private var search: SettingsSearch { .shared }
    @State private var keyMonitor: Any?

    var body: some View {
        let rows = search.rows
        VStack(alignment: .leading, spacing: 0) {
            if rows.isEmpty {
                Text("No Results")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            ForEach(Array(rows.enumerated()), id: \.element) { index, row in
                if index > 0, row == .ask || rows[index - 1] == .ask { Divider().padding(.vertical, 3) }
                Button { search.activate(row) } label: {
                    ResultRow(row: row, selected: index == search.selection)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .onHover { if $0 { search.selection = index } }
            }
        }
        .padding(5)
        .frame(width: 300)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
        .onAppear(perform: installKeyMonitor)
        .onDisappear(perform: removeKeyMonitor)
    }

    /// The search field keeps keyboard focus, so arrow keys are picked up with a local event monitor.
    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            switch event.keyCode {
            case 125: SettingsSearch.shared.moveSelection(by: 1); return nil   // ↓
            case 126: SettingsSearch.shared.moveSelection(by: -1); return nil  // ↑
            default: return event
            }
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }
}

private struct ResultRow: View {
    private enum TitleCenter: AlignmentID {
        static func defaultValue(in dimensions: ViewDimensions) -> CGFloat {
            dimensions[VerticalAlignment.center]
        }
    }

    private static let titleCenter = VerticalAlignment(TitleCenter.self)

    let row: SettingsSearch.Row
    let selected: Bool
    private var search: SettingsSearch { .shared }

    var body: some View {
        HStack(alignment: Self.titleCenter, spacing: 8) {
            content
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .foregroundStyle(selected ? Color.white : Color.primary)
        .background(RoundedRectangle(cornerRadius: 5).fill(selected ? Color.accentColor : Color.clear))
    }

    @ViewBuilder private var content: some View {
        switch row {
        case .hit(let hit):
            let catalog = search.catalog
            let location = catalog.settings[hit.setting].location
            if let pane = PaneRegistry.pane(id: location.pane) {
                PaneIconView(icon: pane.icon, size: 20)
            }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(catalog.title(of: hit.setting)).lineLimit(1)
                    if Bookmarks.shared.contains(hit.id) {
                        Image(systemName: "bookmark.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(selected ? Color.white : Color.orange)
                            .help("Bookmarked")
                    }
                }
                .alignmentGuide(Self.titleCenter) { $0[VerticalAlignment.center] }
                if location.tab != nil || location.section != nil || catalog.settings[hit.setting].id.contains(".") {
                    Text(search.locationText(for: hit.setting))
                        .font(.system(size: 10))
                        .foregroundStyle(selected ? Color.white.opacity(0.8) : Color.secondary)
                        .lineLimit(1)
                }
            }
        case .ask:
            Image(systemName: "sparkles")
                .frame(width: 20)
                .foregroundStyle(selected ? Color.white : Color.purple)
            VStack(alignment: .leading, spacing: 1) {
                switch search.askState {
                case .idle:
                    Text("Ask: “\(search.query)”").lineLimit(1)
                        .alignmentGuide(Self.titleCenter) { $0[VerticalAlignment.center] }
                    Text("Let Apple Intelligence find the setting")
                        .font(.system(size: 10))
                        .foregroundStyle(selected ? Color.white.opacity(0.8) : Color.secondary)
                case .thinking:
                    HStack(spacing: 6) {
                        Text("Finding the right setting…")
                        ProgressView().controlSize(.mini)
                    }
                case .noMatch:
                    Text("No matching setting found")
                case .failed:
                    Text("Apple Intelligence couldn't answer")
                }
            }
        }
    }
}
