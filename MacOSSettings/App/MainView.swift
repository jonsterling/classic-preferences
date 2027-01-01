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

            if #available(macOS 26, *) {
                ToolbarSpacer(.fixed, placement: .primaryAction)
                    .customizationBehavior(.disabled)
            }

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

            if #available(macOS 26, *) {
                ToolbarSpacer(.flexible, placement: .primaryAction)
                    .customizationBehavior(.disabled)
            } else {
                ToolbarItem(id: "space", placement: .primaryAction) { Spacer() }
                    .customizationBehavior(.disabled)
            }
            searchItem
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
        .customizationBehavior(.disabled)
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
        let field = NSSearchField()
        field.placeholderString = "Search"
        field.delegate = context.coordinator
        focus.field = field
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
