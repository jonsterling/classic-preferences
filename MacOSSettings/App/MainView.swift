import SwiftUI

/// Classic System Preferences width.
let preferencesWindowWidth: CGFloat = 668

struct MainView: View {
    @Bindable var model: AppModel
    @State private var showBookmarks = false
    @State private var searchFocus = ToolbarSearchFocus()
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Group {
            if let pane = model.currentPane {
                PaneHost(pane: pane)
                    .id(pane.id)
            } else {
                GridView()
                    .contentShape(Rectangle())
                    .simultaneousGesture(TapGesture().onEnded {
                        searchFocus.clear()
                        if !model.searchText.isEmpty { model.searchText = "" }
                    })
            }
        }
        .frame(width: preferencesWindowWidth)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .topTrailing) {
            if model.isSearching {
                SearchResultsView().padding(.top, 6).padding(.trailing, 10)
            }
        }
        .environment(model)
        .navigationTitle(model.currentPane?.title ?? "System Preferences")
        .toolbar(id: "preferences") {
            ToolbarItem(id: "history", placement: .navigation) {
                // The outer group supplies the toolbar and palette title. The inner group draws the segments.
                ControlGroup("Back/Forward") {
                    ControlGroup {
                        Button("Back", systemImage: "chevron.left") { model.goBack() }
                            .disabled(!model.canGoBack)
                            .help("Back")
                        Button("Forward", systemImage: "chevron.right") { model.goForward() }
                            .disabled(!model.canGoForward)
                            .help("Forward")
                    }
                    .controlGroupStyle(.navigation)
                }
                .focusEffectDisabled()
                .accessibilityLabel("Back/Forward")
            }
            .customizationBehavior(.disabled)

            ToolbarSpacer(.fixed, placement: .primaryAction)
                .customizationBehavior(.disabled)

            ToolbarItem(id: "showAll", placement: .primaryAction) {
                Button { model.showAll() } label: { Label("Show All", systemImage: "square.grid.4x3.fill") }
                    .help("Show All")
                    .focusEffectDisabled()
            }
            .customizationBehavior(.disabled)

            ToolbarItem(id: "bookmarks", placement: .primaryAction) {
                Button { showBookmarks.toggle() } label: {
                    Label("Bookmarks", systemImage: Bookmarks.shared.ids.isEmpty ? "bookmark" : "bookmark.fill")
                }
                .help("Bookmarks")
                .focusEffectDisabled()
                .popover(isPresented: $showBookmarks, arrowEdge: .bottom) {
                    BookmarksView { showBookmarks = false }
                }
            }

            ToolbarSpacer(.flexible, placement: .primaryAction)
                .customizationBehavior(.disabled)
            searchItem
        }
        .background {
            PreferencesToolbarCustomization().allowsHitTesting(false)
        }
        .focusedSceneValue(\.preferencesSearchFocus, searchFocus)
        .onAppear {
            AppActivation.openMainWindow = { [openWindow] in openWindow(id: "main") }
            if WelcomeView.shouldShowAtLaunch { model.showWelcome = true }
        }
        .sheet(isPresented: $model.showWelcome) {
            WelcomeView { model.showWelcome = false }
        }
        .alert("Preferences", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    // A standalone NSSearchField avoids the .searchable snapshot crash during customisation.
    // See https://openradar.appspot.com/FB25516979
    private var searchItem: some CustomizableToolbarContent {
        ToolbarItem(id: "preferencesSearch", placement: .primaryAction) {
            ToolbarSearchField(text: $model.searchText, showingPane: model.currentID != nil, focus: searchFocus)
                .accessibilityLabel("Search")
                .frame(width: 190)
        }
        // The palette's compact default-set preview otherwise drops the search field.
			  // WTF SwiftUI!
        .visibilityPriority(.high)
				.customizationBehavior(.disabled)
    }
}

private struct PreferencesToolbarCustomization: NSViewRepresentable {
    func makeNSView(context: Context) -> ToolbarPolicyView { ToolbarPolicyView() }

    func updateNSView(_ view: ToolbarPolicyView, context: Context) {
        view.installWhenReady()
    }

    final class ToolbarPolicyView: NSView, NSToolbarDelegate {
        private let bookmarks = NSToolbarItem.Identifier("bookmarks")
        private let search = NSToolbarItem.Identifier("preferencesSearch")
        private weak var toolbar: NSToolbar?
        private weak var original: (any NSToolbarDelegate)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if toolbar !== window?.toolbar {
                if toolbar?.delegate === self {
                    toolbar?.delegate = original
                }
                toolbar = nil
            }
            installWhenReady()
        }

        func installWhenReady() {
            guard let window, window.toolbar?.delegate !== self else { return }
            // SwiftUI sets up its toolbar while attaching the window's content.
            Task { @MainActor [weak self] in
                guard let self, let toolbar = self.window?.toolbar,
                      let original = toolbar.delegate, original !== self else { return }
                self.toolbar = toolbar
                self.original = original
                toolbar.delegate = self
                self.restoreSearchSpacing(in: toolbar)
            }
        }

        private func restoreSearchSpacing(in toolbar: NSToolbar) {
            let currentItems = toolbar.itemIdentifiers
            let bookmarksIndex = currentItems.firstIndex(of: bookmarks)
            var lockedItems = currentItems.filter { $0 != bookmarks }
            guard let searchIndex = lockedItems.firstIndex(of: search) else { return }

            let spacerIndex: Int
            if searchIndex > 0, lockedItems[searchIndex - 1] == .space {
                spacerIndex = searchIndex - 1
            } else {
                spacerIndex = searchIndex
                lockedItems.insert(.space, at: spacerIndex)
            }

            if let bookmarksIndex {
                lockedItems.insert(bookmarks, at: min(bookmarksIndex, spacerIndex))
            }
            if lockedItems != currentItems {
                toolbar.itemIdentifiers = lockedItems
            }
        }

        func toolbarImmovableItemIdentifiers(_ toolbar: NSToolbar) -> Set<NSToolbarItem.Identifier> {
            // SwiftUI's disabled customization behavior skips the standard spacer identifiers.
            Set(toolbarAllowedItemIdentifiers(toolbar)).subtracting([bookmarks])
        }

        func toolbar(_ toolbar: NSToolbar, itemIdentifier: NSToolbarItem.Identifier, canBeInsertedAt index: Int) -> Bool {
            guard itemIdentifier == bookmarks,
                  original?.toolbar?(toolbar, itemIdentifier: itemIdentifier, canBeInsertedAt: index) ?? true else {
                return false
            }
            if index == NSNotFound { return true }

            // Use the order after removing the dragged item. The slot immediately
            // before Search is reserved for its fixed spacer.
            let lockedItems = toolbar.itemIdentifiers.filter { $0 != bookmarks }
            guard let searchIndex = lockedItems.firstIndex(of: search) else { return true }
            return index < searchIndex
        }

        func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
            original?.toolbarAllowedItemIdentifiers?(toolbar) ?? []
        }

        func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
            original?.toolbarDefaultItemIdentifiers?(toolbar) ?? []
        }

        func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
            original?.toolbarSelectableItemIdentifiers?(toolbar) ?? []
        }

        func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                     willBeInsertedIntoToolbar insert: Bool) -> NSToolbarItem? {
            original?.toolbar?(toolbar, itemForItemIdentifier: identifier, willBeInsertedIntoToolbar: insert)
        }

        func toolbarWillAddItem(_ notification: Notification) {
            original?.toolbarWillAddItem?(notification)
        }

        func toolbarDidRemoveItem(_ notification: Notification) {
            original?.toolbarDidRemoveItem?(notification)
        }
    }
}

@MainActor
final class ToolbarSearchFocus {
    weak var field: NSSearchField?

    func focus() {
        guard let field else { return }
        field.window?.makeFirstResponder(field)
    }

    func clear() {
        guard let field, field.currentEditor() != nil else { return }
        field.window?.makeFirstResponder(nil)
    }
}

private struct ToolbarSearchField: NSViewRepresentable {
    @Binding var text: String
    let showingPane: Bool
    let focus: ToolbarSearchFocus

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSSearchField {
        let field = SearchField()
        field.focus = focus
        field.placeholderString = "Search"
        field.delegate = context.coordinator
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        // End editing when navigation opens a pane.
        if showingPane && !context.coordinator.wasShowingPane, field.currentEditor() != nil {
            field.window?.makeFirstResponder(nil)
        }
        context.coordinator.wasShowingPane = showingPane
        if field.stringValue != text { field.stringValue = text }
    }

    private final class SearchField: NSSearchField {
        weak var focus: ToolbarSearchFocus?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // The customization palette creates its own copy of the search field.
            if window?.toolbar != nil {
                focus?.field = self
            } else if focus?.field === self {
                focus?.field = nil
            }
        }
    }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        let text: Binding<String>
        var wasShowingPane = false

        init(text: Binding<String>) { self.text = text }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSSearchField else { return }
            text.wrappedValue = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
            SettingsSearch.shared.activateSelection()
            return true
        }
    }
}

/// Hosts a single pane plus the footer with the System Settings fallback.
struct PaneHost: View {
    let pane: Pane

    var body: some View {
        VStack(spacing: 0) {
            pane.makeView()
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .top)
                .overlayPreferenceValue(SearchSpotlightKey.self) { anchor in
                    GeometryReader { proxy in
                        if let anchor { SearchSpotlight(rect: proxy[anchor]) }
                    }
                }

            if let settingsID = pane.settingsID {
                Divider()
                HStack {
                    Spacer()
                    Button("Open in System Settings…") { DeepLink.open(settingsID) }
                        .controlSize(.small)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
            }
        }
    }
}
