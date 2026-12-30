import SwiftUI
import AppKit

// Like the classic app: opening a search result dims the pane and puts a spotlight on the matching control.
// The same tag makes the control bookmarkable: right-click → "Add to Bookmarks", shown with a dot beside it.

extension View {
    func bookmarkMenu(_ id: String) -> some View {
        contextMenu {
            if Bookmarks.shared.contains(id) {
                Button("Remove from Bookmarks", systemImage: "bookmark.slash") { Bookmarks.shared.remove(id) }
            } else {
                Button("Add to Bookmarks", systemImage: "bookmark") { Bookmarks.shared.toggle(id) }
            }
        }
    }

    /// Marks this control (or row) as the place of search catalog entry `id` ("general.appearance"). Opening that
    /// search result scrolls it into view and spotlights it for a moment, and right-clicking it offers to bookmark it.
    ///
    /// Pass `bookmarkable: false` where the view only stands in for the setting (the button opening the sheet that
    /// holds it, a list of categories) or repeats on every row of a list.
    func searchTarget(_ id: String, bookmarkable: Bool = true) -> some View {
        modifier(SearchTargetModifier(id: id, bookmarkable: bookmarkable))
    }
}

/// Bounds of the control currently spotlighted, collected by `PaneHost`.
struct SearchSpotlightKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

private struct SearchTargetModifier: ViewModifier {
    let id: String
    let bookmarkable: Bool
    @State private var active = false
    @State private var generation = UUID()

    func body(content: Content) -> some View {
        if bookmarkable {
            spotlighted(content)
                .overlay(alignment: .topLeading) {
                    // Beside the first line, so rows with a subtitle or a slider keep it next to their title.
                    if Bookmarks.shared.contains(id) { BookmarkDot().offset(x: -12, y: 5.5) }
                }
                .bookmarkMenu(id)
        } else {
            spotlighted(content)
        }
    }

    private func spotlighted(_ content: Content) -> some View {
        content
            // `transform…` keeps a spotlight published by a tagged child (chained or nested tags).
            .transformAnchorPreference(key: SearchSpotlightKey.self, value: .bounds) { value, anchor in
                if active { value = anchor }
            }
            .background(ScrollIntoView(active: active))
            .onAppear(perform: check)
            .onChange(of: AppModel.shared.pendingHighlight) { _, new in
                // Another result was opened: give way to it.
                if new != nil, new != id {
                    generation = UUID()
                    if active { withAnimation(.easeIn(duration: 0.2)) { active = false } }
                }
                check()
            }
    }

    private func check() {
        guard AppModel.shared.consumeHighlight(id) else { return }
        let generation = UUID()
        self.generation = generation
        Task { @MainActor in
            // Let the tab switch and window resize settle first.
            try? await Task.sleep(for: .milliseconds(250))
            guard self.generation == generation else { return }
            withAnimation(.easeOut(duration: 0.25)) { active = true }
            try? await Task.sleep(for: .seconds(2.2))
            guard self.generation == generation else { return }
            withAnimation(.easeIn(duration: 0.6)) { active = false }
        }
    }
}

/// Scrolls the enclosing scroll view (if any) so the view is visible when `active` turns on.
private struct ScrollIntoView: NSViewRepresentable {
    let active: Bool

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        guard active else { return }
        DispatchQueue.main.async { view.scrollToVisible(view.bounds.insetBy(dx: 0, dy: -24)) }
    }
}

/// Dims everything except a soft-edged hole around `rect`, with an accent ring around it.
struct SearchSpotlight: View {
    let rect: CGRect

    var body: some View {
        let hole = rect.insetBy(dx: -10, dy: -7)
        ZStack {
            Color.black.opacity(0.38)
                .mask {
                    Rectangle()
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .frame(width: hole.width, height: hole.height)
                                .position(x: hole.midX, y: hole.midY)
                                .blur(radius: 6)
                                .blendMode(.destinationOut)
                        }
                        .compositingGroup()
                }
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.accentColor, lineWidth: 2.5)
                .shadow(color: .accentColor.opacity(0.8), radius: 6)
                .frame(width: hole.width, height: hole.height)
                .position(x: hole.midX, y: hole.midY)
        }
        .allowsHitTesting(false)
        .transition(.opacity)
    }
}

/// The subtle marker beside a bookmarked control.
struct BookmarkDot: View {
    var body: some View {
        Circle()
            .fill(Color.orange)
            .frame(width: 6, height: 6)
            .help("Bookmarked")
            .accessibilityLabel("Bookmarked")
    }
}
