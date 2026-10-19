import Foundation
import Observation

/// Search state behind the toolbar search field: instant results while typing, refined by embeddings shortly
/// after, plus an "Ask" row that lets the on-device model pick among the top candidates for sentence-like queries.
@Observable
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

    @ObservationIgnored let engine: SettingsSearchEngine?
    @ObservationIgnored private let modelAvailable = SettingPicker.isAvailable
    @ObservationIgnored private var refineTask: Task<Void, Never>?
    @ObservationIgnored private var askTask: Task<Void, Never>?
    @ObservationIgnored private var prewarmed = false

    private init() {
        do {
            engine = SettingsSearchEngine(catalog: try SearchCatalog.load())
        } catch {
            NSLog("Search catalog failed to load: \(error)")
            engine = nil
        }
        guard let engine else { return }
        let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "MacOSSettings")
            .appendingPathComponent("SearchEmbeddings")
        Task.detached(priority: .utility) {
            let index = SemanticIndex(catalog: engine.catalog, cacheDirectory: cache)
            engine.semantic = index.isEmpty ? nil : index
            await MainActor.run { SettingsSearch.shared.refine() }
        }
    }

    var catalog: SearchCatalog? { engine?.catalog }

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
        query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        askTask?.cancel()
        askState = .idle
        selection = 0
        guard let engine, !query.isEmpty else {
            refineTask?.cancel()
            results = []
            return
        }
        results = Array(engine.search(query, useSemantic: false, boosted: Set(Bookmarks.shared.ids)).prefix(Self.maxResults))
        if offersAsk, !prewarmed {
            prewarmed = true
            SettingPicker.prewarm()
        }
        refine(after: .milliseconds(120))
    }

    /// Re-ranks the current query with embeddings (once they're built).
    private func refine(after delay: Duration = .zero) {
        refineTask?.cancel()
        guard let engine, engine.semantic != nil, !query.isEmpty else { return }
        let query = query
        let boosted = Set(Bookmarks.shared.ids)
        refineTask = Task { @MainActor in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            let hits = await Task.detached(priority: .userInitiated) { engine.search(query, boosted: boosted) }.value
            guard !Task.isCancelled, query == self.query else { return }
            let selected = rows.indices.contains(selection) ? rows[selection] : nil
            results = Array(hits.prefix(Self.maxResults))
            selection = selected.flatMap { rows.firstIndex(of: $0) } ?? 0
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
        case .hit(let hit): AppModel.shared.open(setting: hit.setting)
        case .ask: ask()
        }
    }

    /// "Displays › Night Shift"
    func locationText(for setting: Int) -> String {
        guard let catalog else { return "" }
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
        guard let engine, askState != .thinking else { return }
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
