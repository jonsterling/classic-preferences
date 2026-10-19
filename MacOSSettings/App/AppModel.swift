import SwiftUI
import Observation

/// Navigation and search state for the single preferences window.
@Observable
final class AppModel {
    static let shared = AppModel()

    private(set) var currentID: String?
    private var backStack: [String?] = []
    private var forwardStack: [String?] = []

    var errorMessage: String?

    var searchText = "" {
        didSet {
            // Like the classic app: typing a search returns to the icon grid.
            if !searchText.isEmpty, currentID != nil { navigate(to: nil) }
        }
    }

    var currentPane: Pane? { currentID.flatMap(PaneRegistry.pane(id:)) }
    var canGoBack: Bool { !backStack.isEmpty }
    var canGoForward: Bool { !forwardStack.isEmpty }
    var isSearching: Bool { !searchText.trimmingCharacters(in: .whitespaces).isEmpty }

    var searchResults: [Pane] {
        guard isSearching else { return [] }
        return PaneRegistry.all.filter { $0.matches(searchText) }
    }

    func open(_ id: String) {
        searchText = ""
        navigate(to: id)
    }

    func showAll() {
        navigate(to: nil)
    }

    func goBack() {
        guard let previous = backStack.popLast() else { return }
        forwardStack.append(currentID)
        currentID = previous
    }

    func goForward() {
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
