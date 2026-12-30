import SwiftUI

/// Classic System Preferences width.
let preferencesWindowWidth: CGFloat = 668

struct MainView: View {
    @Bindable var model: AppModel
    @State private var showBookmarks = false
    @FocusState private var searchFocused: Bool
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
                        searchFocused = false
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
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                ControlGroup {
                    Button { model.goBack() } label: { Image(systemName: "chevron.left") }
                        .disabled(!model.canGoBack)
                        .help("Back")
                    Button { model.goForward() } label: { Image(systemName: "chevron.right") }
                        .disabled(!model.canGoForward)
                        .help("Forward")
                }
                .controlGroupStyle(.navigation)
                .focusEffectDisabled()

                Button { model.showAll() } label: { Image(systemName: "square.grid.4x3.fill") }
                    .help("Show All")
                    .focusEffectDisabled()

                Button { showBookmarks.toggle() } label: {
                    Image(systemName: Bookmarks.shared.ids.isEmpty ? "bookmark" : "bookmark.fill")
                }
                .help("Bookmarks")
                .focusEffectDisabled()
                .popover(isPresented: $showBookmarks, arrowEdge: .bottom) {
                    BookmarksView { showBookmarks = false }
                }
            }
        }
        .searchable(text: $model.searchText, placement: .toolbar, prompt: "Search")
        .searchFocused($searchFocused)
        .onChange(of: model.currentID) { _, pane in
            if pane != nil { searchFocused = false }
        }
        .focusedSceneValue(\.focusPreferencesSearch, $searchFocused)
        .onSubmit(of: .search) {
            SettingsSearch.shared.activateSelection()
        }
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
