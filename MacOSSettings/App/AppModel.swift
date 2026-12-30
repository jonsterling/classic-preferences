import SwiftUI
import Observation

/// Navigation and search state for the single preferences window.
@Observable
@MainActor
final class AppModel {
    static let shared = AppModel()

    private(set) var currentID: String?
    private var backStack: [String?] = []
    private var forwardStack: [String?] = []

    var errorMessage: String?
    /// The welcome guide sheet (first launch, Help › Welcome Guide).
    var showWelcome = false

    var searchText = "" {
        didSet {
            // The search field can write its current value again when it loses focus.
            guard searchText != oldValue else { return }
            // Like the classic app: typing a search returns to the icon grid.
            if !searchText.isEmpty, currentID != nil { navigate(to: nil) }
            SettingsSearch.shared.update(searchText)
        }
    }

    /// Tab (`PrefTabView` title) and sidebar item to select once the opened pane appears; cleared when consumed.
    var pendingTab: String?
    var pendingSection: String?
    /// Search catalog id of the control to spotlight once it appears (see `searchTarget(_:)`).
    var pendingHighlight: String?
    private var highlightRequested = Date.distantPast

    var currentPane: Pane? { currentID.flatMap(PaneRegistry.pane(id:)) }
    var canGoBack: Bool { !backStack.isEmpty }
    var canGoForward: Bool { !forwardStack.isEmpty }
    var isSearching: Bool { currentID == nil && !searchText.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Panes containing a current search result, spotlighted in the grid.
    var matchingPaneIDs: Set<String> {
        guard isSearching else { return [] }
        let catalog = SettingsSearch.shared.catalog
        return Set(SettingsSearch.shared.results.map { catalog.settings[$0.setting].location.pane })
    }

    func open(_ id: String, tab: String? = nil, section: String? = nil) {
        searchText = ""
        openPane(id, tab: tab, section: section)
    }

    private func openPane(_ id: String, tab: String?, section: String?) {
        pendingTab = tab
        pendingSection = section
        pendingHighlight = nil
        navigate(to: id)
    }

    /// Opens the pane of a search catalog entry at its tab and sidebar item.
    func open(setting: Int) {
        let entry = SettingsSearch.shared.catalog.settings[setting]
        openPane(entry.location.pane, tab: entry.location.tab, section: entry.location.section)
        pendingHighlight = entry.id
        highlightRequested = Date()
    }

    /// True (once) if the control for `id` should be spotlighted now. Requests expire after a few seconds, so
    /// switching to a tab later doesn't flash an old result.
    func consumeHighlight(_ id: String) -> Bool {
        guard pendingHighlight == id, Date().timeIntervalSince(highlightRequested) < 4 else { return false }
        pendingHighlight = nil
        return true
    }

    func showAll() {
        navigate(to: nil)
    }

    func goBack() {
        pendingTab = nil
        pendingSection = nil
        pendingHighlight = nil
        guard let previous = backStack.popLast() else { return }
        forwardStack.append(currentID)
        currentID = previous
    }

    func goForward() {
        pendingTab = nil
        pendingSection = nil
        pendingHighlight = nil
        guard let next = forwardStack.popLast() else { return }
        backStack.append(currentID)
        currentID = next
    }

    func showError(_ message: String) {
        errorMessage = message
    }

    private func navigate(to id: String?) {
        guard id != currentID else { return }
        backStack.append(currentID)
        forwardStack.removeAll()
        currentID = id
    }
}
