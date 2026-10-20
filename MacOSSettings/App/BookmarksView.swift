import SwiftUI

/// Popover from the toolbar's bookmark button: the bookmarked settings, in the user's order. Clicking one opens it
/// (with the spotlight); drag to reorder, right-click or the × to remove.
struct BookmarksView: View {
    var dismiss: () -> Void = {}
    @State private var hovered: String?

    private var bookmarks: Bookmarks { .shared }
    private var search: SettingsSearch { .shared }

    var body: some View {
        let settings = search.catalog.map { bookmarks.settings(in: $0) } ?? []
        VStack(alignment: .leading, spacing: 0) {
            Text("Bookmarks")
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 6)

            if settings.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "bookmark")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(.secondary)
                    Text("No Bookmarks")
                        .font(.system(size: 13, weight: .medium))
                    Text("Right-click (or Control-click) a setting in any pane and choose “Add to Bookmarks” to keep it here. Bookmarked settings have an orange dot and rank higher in search.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 20)
            } else {
                List {
                    ForEach(settings, id: \.self) { setting in
                        row(setting)
                    }
                    .onMove { bookmarks.move(fromOffsets: $0, toOffset: $1) }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .frame(height: min(CGFloat(settings.count) * 40 + 8, 420))
                .padding(.bottom, 6)
            }
        }
        .frame(width: 320)
    }

    @ViewBuilder private func row(_ setting: Int) -> some View {
        if let catalog = search.catalog {
            let entry = catalog.settings[setting]
            HStack(spacing: 8) {
                if let pane = PaneRegistry.pane(id: entry.location.pane) {
                    PaneIconView(icon: pane.icon, size: 22)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(catalog.title(of: setting)).lineLimit(1)
                    Text(search.locationText(for: setting))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if hovered == entry.id {
                    Button { bookmarks.remove(entry.id) } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Remove from Bookmarks")
                }
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
            .onHover { hovered = $0 ? entry.id : (hovered == entry.id ? nil : hovered) }
            .onTapGesture {
                dismiss()
                AppModel.shared.open(setting: setting)
            }
            .contextMenu {
                Button("Open") { dismiss(); AppModel.shared.open(setting: setting) }
                Button("Remove from Bookmarks", systemImage: "bookmark.slash") { bookmarks.remove(entry.id) }
            }
        }
    }
}
