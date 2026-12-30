import Foundation

/// Language-independent text normalization shared by the catalog, the index and queries.
enum SearchText {
    /// Lowercased, without diacritics or full-width forms ("Éclair" → "eclair").
    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// Whitespace-separated words of `text`, folded. A word with inner punctuation ("wi-fi", "f.lux") yields its
    /// joined form first and its parts after it, so both "wifi" and "wi fi" match.
    static func words(_ text: String) -> [[String]] {
        fold(text).split(whereSeparator: \.isWhitespace).compactMap { word in
            let parts = word.split { !$0.isLetter && !$0.isNumber }.map(String.init)
            guard !parts.isEmpty else { return nil }
            return parts.count == 1 ? parts : [parts.joined()] + parts
        }
    }

    /// Restricted Damerau-Levenshtein distance, giving up (returning `limit + 1`) once it exceeds `limit`.
    static func editDistance(_ a: [Character], _ b: [Character], limit: Int) -> Int {
        if abs(a.count - b.count) > limit { return limit + 1 }
        if a.isEmpty || b.isEmpty { return max(a.count, b.count) }
        var previous2 = [Int](repeating: 0, count: b.count + 1)
        var previous = Array(0...b.count)
        var current = [Int](repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            current[0] = i
            var rowMin = i
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                var value = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] {
                    value = min(value, previous2[j - 2] + 1)
                }
                current[j] = value
                rowMin = min(rowMin, value)
            }
            if rowMin > limit { return limit + 1 }
            (previous2, previous, current) = (previous, current, previous2)
        }
        return previous[b.count]
    }
}

/// Token matching over all phrasings: tolerant of word order, unfinished last words, plural/verb endings and
/// small typos, and weighted so rare words ("yellow") count more than common ones ("screen").
struct LexicalIndex: Sendable {
    /// A phrase as slots; each slot holds the alternative spellings of one word (see `SearchText.words`).
    private struct IndexedPhrase: Sendable {
        let setting: Int
        let slots: [[Int]]
        let normalized: String
        let isTitle: Bool
    }

    private let phrases: [IndexedPhrase]
    private let vocabulary: [[Character]]
    private let vocabularyIndex: [String: Int]
    /// Inverse document frequency per vocabulary word, with settings as documents.
    private let idf: [Double]
    private let maxIDF: Double
    private let stopwords: Set<String>

    init(catalog: SearchCatalog) {
        var vocabularyIndex: [String: Int] = [:]
        var vocabulary: [[Character]] = []
        func id(_ word: String) -> Int {
            if let existing = vocabularyIndex[word] { return existing }
            vocabularyIndex[word] = vocabulary.count
            vocabulary.append(Array(word))
            return vocabulary.count - 1
        }

        let stopwords = catalog.languages.reduce(into: Set<String>()) { $0.formUnion($1.stopwords) }
        var settingsPerWord: [Int: Set<Int>] = [:]
        var phrases: [IndexedPhrase] = []
        for phrase in catalog.phrases {
            let words = SearchText.words(phrase.text)
            var slots = words.filter { !stopwords.contains($0[0]) }
            if slots.isEmpty { slots = words }
            let ids = slots.map { $0.map(id) }
            for word in ids.joined() { settingsPerWord[word, default: []].insert(phrase.setting) }
            phrases.append(IndexedPhrase(setting: phrase.setting, slots: ids,
                                         normalized: words.map { $0[0] }.joined(separator: " "),
                                         isTitle: phrase.isTitle))
        }

        let count = Double(max(catalog.settings.count, 1))
        idf = (0..<vocabulary.count).map { log(1 + count / Double(settingsPerWord[$0]?.count ?? 1)) }
        maxIDF = log(1 + count)
        self.phrases = phrases
        self.vocabulary = vocabulary
        self.vocabularyIndex = vocabularyIndex
        self.stopwords = stopwords
    }

    /// Best lexical score in 0…1 per setting index (only settings with a score above zero).
    func scores(for query: String) -> (scores: [Int: Double], fullMatches: Set<Int>, hasStrongMatch: Bool) {
        let allWords = SearchText.words(query)
        var words = allWords.filter { !stopwords.contains($0[0]) }
        if words.isEmpty { words = allWords }
        guard !words.isEmpty else { return ([:], [], false) }
        let normalizedQuery = words.map { $0[0] }.joined(separator: " ")

        // Similarity of each query word to every vocabulary word it matches at all.
        var matches: [[Int: Double]] = []
        var weights: [Double] = []
        for (position, alternatives) in words.enumerated() {
            let isLast = position == words.count - 1
            var best: [Int: Double] = [:]
            for alternative in alternatives {
                let query = Array(alternative)
                for (index, word) in vocabulary.enumerated() {
                    let score = Self.similarity(query, word, isLast: isLast)
                    if score > 0, score > best[index] ?? 0 { best[index] = score }
                }
            }
            matches.append(best)
            // A word's weight is the rarity of its best match; unknown words weigh like the rarest word.
            let strongest = best.max { lhs, rhs in
                lhs.value != rhs.value ? lhs.value < rhs.value : idf[lhs.key] < idf[rhs.key]
            }
            weights.append(strongest.map { idf[$0.key] } ?? maxIDF)
        }
        let totalWeight = weights.reduce(0, +)

        var result: [Int: Double] = [:]
        var fullMatches = Set<Int>()
        var hasStrongMatch = false
        let singleLetterPrefix = words.count > 1 && words.last?[0].count == 1
        for phrase in phrases {
            var score: Double
            var matchesAll = true
            if phrase.normalized == normalizedQuery {
                score = 1
            } else {
                var covered = 0.0
                var onlyLastPrefix = singleLetterPrefix
                var usedSlots = Set<Int>()
                for (q, match) in matches.enumerated() {
                    var best = 0.0
                    var bestSlot = -1
                    for (s, slot) in phrase.slots.enumerated() {
                        for word in slot {
                            if let value = match[word], value > best { best = value; bestSlot = s }
                        }
                    }
                    covered += weights[q] * best
                    if best > 0 && q < matches.count - 1 { onlyLastPrefix = false }
                    if best == 0 { matchesAll = false }
                    if best >= 0.6 { usedSlots.insert(bestSlot) }
                }
                guard covered > 0, !onlyLastPrefix else { continue }
                let coverage = covered / totalWeight
                let precision = Double(usedSlots.count) / Double(max(phrase.slots.count, 1))
                score = coverage * (0.75 + 0.25 * precision) * 0.97
            }
            if phrase.isTitle { score *= 1.02 } // exact title beats an equal phrasing match
            if matchesAll {
                fullMatches.insert(phrase.setting)
                // A one-letter prefix scores only 0.6. Keep filtering partial hits
                // while typing "input d" without boosting the prefix's ranking.
                if score >= 0.8 || singleLetterPrefix { hasStrongMatch = true }
            }
            if score > result[phrase.setting] ?? 0 { result[phrase.setting] = score }
        }
        return (result, fullMatches, hasStrongMatch)
    }

    /// How well query word `q` matches index word `d`, 0…1.
    static func similarity(_ q: [Character], _ d: [Character], isLast: Bool) -> Double {
        if q == d { return 1 }
        if d.count > q.count, d.starts(with: q) {
            // The query word is the start of the indexed one: unfinished typing, or a stem ("bright" → "brightness").
            if isLast { return q.count >= 2 ? 0.95 : 0.6 }
            return q.count >= 4 ? 0.8 : 0
        }
        if q.count > d.count, d.count >= 4, q.count - d.count <= 3, q.starts(with: d) {
            return 0.85 // "displays" → "display", "sleeping" → "sleep"
        }
        let shorter = min(q.count, d.count)
        if shorter >= 4 {
            let limit = shorter >= 8 ? 2 : 1
            let distance = SearchText.editDistance(q, d, limit: limit)
            if distance == 1 { return 0.75 }
            if distance == 2 && limit == 2 { return 0.6 }
        }
        return 0
    }
}
