import Foundation
import Observation

/// Settings the user bookmarked (right-click a control → "Add to Bookmarks"), as ordered search catalog ids.
///
/// Stored in this app's own defaults (`Bookmarks`), never in a system domain. Launch arguments can override it
/// for snapshots without touching the saved list: `-Bookmarks '(general.appearance, dock.autohide)'`.
@Observable
@MainActor
final class Bookmarks {
    static let shared = Bookmarks()
    private static let key = "Bookmarks"

    private(set) var ids: [String]

    private init() {
        ids = UserDefaults.standard.stringArray(forKey: Self.key) ?? []
    }

    func contains(_ id: String) -> Bool { ids.contains(id) }

    func toggle(_ id: String) {
        if let index = ids.firstIndex(of: id) { ids.remove(at: index) } else { ids.append(id) }
        save()
    }

    func remove(_ id: String) {
        ids.removeAll { $0 == id }
        save()
    }

    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        let moving = source.map { ids[$0] }
        var remaining = ids.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        let insertAt = destination - source.filter { $0 < destination }.count
        remaining.insert(contentsOf: moving, at: insertAt)
        ids = remaining
        save()
    }

    /// Bookmarked catalog entries that still exist, in the user's order.
    func settings(in catalog: SearchCatalog) -> [Int] {
        ids.compactMap { catalog.index(of: $0) }
    }

    private func save() {
        UserDefaults.standard.set(ids, forKey: Self.key)
    }
}
