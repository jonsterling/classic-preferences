import Foundation
import Observation

/// Rank once per query using the indexes available when the user types.
/// Finishing the background index must never reshuffle visible results.
@Observable
@MainActor
final class SettingsSearch {
    static let shared = SettingsSearch()

    enum Row: Hashable {
        case ask
        case hit(SearchHit)
    }

    enum AskState: Equatable {
        case idle, thinking, noMatch, failed
    }

    static let maxResults = 8

    private(set) var query = ""
    private(set) var results: [SearchHit] = []
    private(set) var askState = AskState.idle
    /// Index into `rows` of the highlighted row.
    var selection = 0

    @ObservationIgnored private var indexTask: Task<Void, Never>?
    @ObservationIgnored private lazy var modelAvailable = SettingPicker.isAvailable
    @ObservationIgnored private var askTask: Task<Void, Never>?
    @ObservationIgnored private var prewarmed = false

    private init() {}

    // An early query can share the lexical engine without waiting for embeddings.
    nonisolated private static let engine = SettingsSearchEngine(catalog: try! SearchCatalog.load())

    @MainActor
    func prepareIndex() {
        guard indexTask == nil else { return }
        indexTask = Task.detached(priority: .utility) {
            let engine = SettingsSearch.engine
            let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
                .appendingPathComponent(Bundle.main.bundleIdentifier ?? "MacOSSettings")
                .appendingPathComponent("SearchEmbeddings")
            let index = SemanticIndex(catalog: engine.catalog, cacheDirectory: cache)
            engine.semantic = index.isEmpty ? nil : index
        }
    }

    var catalog: SearchCatalog { Self.engine.catalog }

    /// Longer, sentence-like queries are where the model helps; short keyword queries are handled by search alone.
    var offersAsk: Bool {
        modelAvailable && query.split(whereSeparator: \.isWhitespace).count >= 3
    }

    /// The Ask row leads (and is selected by default) when the query is a real sentence or nothing matched well;
    /// otherwise it trails the results, e.g. "screen too yellow" already finds Night Shift.
    var rows: [Row] {
        let hits = results.map(Row.hit)
        guard offersAsk else { return hits }
        let words = query.split(whereSeparator: \.isWhitespace).count
        return words >= 5 || (results.first?.score ?? 0) < 0.9 ? [.ask] + hits : hits + [.ask]
    }

    func update(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != query else { return }
        query = trimmed
        askTask?.cancel()
        askState = .idle
        selection = 0
        guard !query.isEmpty else {
            results = []
            return
        }
        results = Self.engine.search(query, boosted: Set(Bookmarks.shared.ids), limit: Self.maxResults)
        if offersAsk, !prewarmed {
            prewarmed = true
            SettingPicker.prewarm()
        }
    }

    func moveSelection(by offset: Int) {
        guard !rows.isEmpty else { return }
        selection = min(max(selection + offset, 0), rows.count - 1)
    }

    func activateSelection() {
        guard rows.indices.contains(selection) else { return }
        activate(rows[selection])
    }

    func activate(_ row: Row) {
        switch row {
        case .hit(let hit):
            askTask?.cancel()
            askState = .idle
            // Let the selection event finish before SwiftUI lays out the tabs, as in PaneTile.
            DispatchQueue.main.async { AppModel.shared.open(setting: hit.setting) }
        case .ask: ask()
        }
    }

    /// "Displays › Night Shift"
    func locationText(for setting: Int) -> String {
        let location = catalog.settings[setting].location
        let pane = PaneRegistry.pane(id: location.pane)?.title ?? location.pane
        return ([pane] + [location.tab, location.section].compactMap { $0 }).joined(separator: " › ")
    }

    /// Phrasings in the user's language, or English where that language has none for the setting.
    private func phrasings(of setting: Int, in catalog: SearchCatalog) -> [String] {
        let preferred = catalog.phrasings(of: setting, language: catalog.languages[0].code)
        return preferred.isEmpty ? catalog.phrasings(of: setting, language: "en") : preferred
    }

    private func ask() {
        guard askState != .thinking else { return }
        let engine = Self.engine
        let question = query
        askState = .thinking
        askTask = Task { @MainActor in
            let hits = await Task.detached(priority: .userInitiated) { engine.candidates(for: question) }.value
            let candidates = hits.map { hit in
                SettingPicker.Candidate(id: hit.id,
                                        title: engine.catalog.title(of: hit.setting),
                                        location: locationText(for: hit.setting),
                                        phrasings: phrasings(of: hit.setting, in: engine.catalog))
            }
            do {
                let id = try await SettingPicker.pick(question: question, from: candidates)
                guard !Task.isCancelled, question == query else { return }
                if let id, let setting = engine.catalog.index(of: id) {
                    askState = .idle
                    AppModel.shared.open(setting: setting)
                } else {
                    askState = .noMatch
                }
            } catch {
                guard !Task.isCancelled else { return }
                NSLog("Asking the language model failed: \(error)")
                askState = .failed
            }
        }
    }
}
