import Foundation

struct SearchHit: Identifiable, Hashable, Sendable {
    let setting: Int
    let id: String
    let score: Double
    let lexical: Double
    let semantic: Double
}

/// Combines lexical matching over the phrasings with sentence-embedding similarity.
///
/// Lexical matching is instant and handles most queries ("monitor", "nigh shift"); embeddings rescue queries that
/// share no words with any phrasing. The semantic index is attached later, once it has been built in the background.
final class SettingsSearchEngine: @unchecked Sendable {
    let catalog: SearchCatalog
    private let lexical: LexicalIndex
    private var semanticIndex: SemanticIndex?
    private let lock = NSLock()

    init(catalog: SearchCatalog) {
        self.catalog = catalog
        self.lexical = LexicalIndex(catalog: catalog)
    }

    var semantic: SemanticIndex? {
        get { lock.withLock { semanticIndex } }
        set { lock.withLock { semanticIndex = newValue } }
    }

    /// Results worth showing, best first. Settings in `boosted` (bookmarks) rank higher.
    func search(_ query: String, useSemantic: Bool = true, boosted: Set<String> = [], limit: Int = 12) -> [SearchHit] {
        let hits = rank(query, useSemantic: useSemantic, boosted: boosted)
        guard let top = hits.first?.score else { return [] }
        return Array(hits.prefix { $0.score >= Self.minimumScore && $0.score >= top * 0.55 }.prefix(limit))
    }

    /// The best `count` settings regardless of thresholds, for the language model to choose from.
    func candidates(for query: String, count: Int = 8) -> [SearchHit] {
        Array(rank(query, useSemantic: true, boosted: []).prefix(count))
    }

    /// Added to a bookmarked setting's score, enough to put a matching bookmark above equally good matches.
    static let bookmarkBoost = 0.15

    static let minimumScore = 0.4

    private func rank(_ query: String, useSemantic: Bool, boosted: Set<String>) -> [SearchHit] {
        let lexicalScores = lexical.scores(for: query)
        let similarities = useSemantic ? (semantic?.similarities(for: query) ?? [:]) : [:]

        var hits: [SearchHit] = []
        for setting in Set(lexicalScores.keys).union(similarities.keys) {
            let lex = lexicalScores[setting] ?? 0
            let sem = Self.normalize(similarity: similarities[setting] ?? 0)
            var score = max(lex, 0.85 * sem) + 0.1 * min(lex, sem)
            guard score > 0 else { continue }
            if boosted.contains(catalog.settings[setting].id) { score += Self.bookmarkBoost }
            hits.append(SearchHit(setting: setting, id: catalog.settings[setting].id, score: score, lexical: lex, semantic: sem))
        }
        // Ties (a word that matches a whole pane and one of its settings): the specific setting first.
        return hits.sorted {
            if $0.score != $1.score { return $0.score > $1.score }
            let lhs = catalog.settings[$0.setting].id, rhs = catalog.settings[$1.setting].id
            return (lhs.contains(".") ? 1 : 0, lhs) > (rhs.contains(".") ? 1 : 0, rhs)
        }
    }

    /// Maps raw cosine similarity of `NLEmbedding` sentence vectors to 0…1. Unrelated phrases typically score
    /// 0.2–0.35, paraphrases 0.6 and up.
    private static func normalize(similarity: Double) -> Double {
        min(max((similarity - 0.35) / 0.4, 0), 1)
    }
}
