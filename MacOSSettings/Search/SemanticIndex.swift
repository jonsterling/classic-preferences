import Accelerate
import Foundation
import NaturalLanguage

/// Sentence-embedding similarity over all phrasings, using the on-device `NLEmbedding` models (no download).
///
/// Vectors are computed on first launch (~2 ms per phrase) and cached per language, embedding revision, OS build and
/// phrase list: vectors from different model versions can't be compared, so they're never shipped prebuilt.
/// Languages without a sentence embedding model only get lexical search.
final class SemanticIndex: @unchecked Sendable {
    private struct LanguageIndex {
        let language: String
        let embedding: NLEmbedding
        let dimension: Int
        /// Setting index per row.
        let settings: [Int]
        /// Unit-length vectors, row-major.
        let vectors: [Float]
    }

    private let indexes: [LanguageIndex]
    /// `NLEmbedding` isn't documented as thread-safe; queries are serialized.
    private let lock = NSLock()

    var isEmpty: Bool { indexes.isEmpty }

    /// Builds (or loads from `cacheDirectory`) the vectors for every active language. Slow on first run; call off
    /// the main thread.
    init(catalog: SearchCatalog, cacheDirectory: URL?) {
        var indexes: [LanguageIndex] = []
        for language in catalog.languages {
            guard let embedding = NLEmbedding.sentenceEmbedding(for: NLLanguage(rawValue: language.code)) else { continue }
            let phrases = catalog.phrases.filter { $0.language == language.code }
            let texts = phrases.map { SearchText.fold($0.text) }
            let dimension = embedding.dimension
            let cacheURL = cacheDirectory.map {
                $0.appendingPathComponent(Self.cacheName(language: language.code, revision: embedding.revision,
                                                         dimension: dimension, texts: texts))
            }

            var vectors: [Float]
            if let cacheURL, let cached = Self.readCache(cacheURL, count: texts.count * dimension) {
                vectors = cached
            } else {
                vectors = [Float](repeating: 0, count: texts.count * dimension)
                for (row, text) in texts.enumerated() {
                    guard let vector = embedding.vector(for: text) else { continue }
                    Self.storeNormalized(vector, into: &vectors, at: row * dimension)
                }
                if let cacheURL { Self.writeCache(vectors, to: cacheURL, directory: cacheDirectory!) }
            }
            indexes.append(LanguageIndex(language: language.code, embedding: embedding, dimension: dimension,
                                         settings: phrases.map(\.setting), vectors: vectors))
        }
        self.indexes = indexes
    }

    /// Highest cosine similarity (-1…1) between the query and any phrase of each setting, across languages.
    func similarities(for query: String) -> [Int: Double] {
        let text = SearchText.fold(query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [:] }
        var result: [Int: Double] = [:]
        for index in indexes {
            lock.lock()
            let raw = index.embedding.vector(for: text)
            lock.unlock()
            guard let raw else { continue }

            var query = [Float](repeating: 0, count: index.dimension)
            Self.storeNormalized(raw, into: &query, at: 0)
            index.vectors.withUnsafeBufferPointer { vectors in
                query.withUnsafeBufferPointer { q in
                    for (row, setting) in index.settings.enumerated() {
                        let base = row * index.dimension
                        var dot: Float = 0
                        vDSP_dotpr(vectors.baseAddress! + base, 1, q.baseAddress!, 1, &dot, vDSP_Length(index.dimension))
                        if Double(dot) > result[setting] ?? -1 { result[setting] = Double(dot) }
                    }
                }
            }
        }
        return result
    }

    // MARK: - Vectors and cache

    private static func storeNormalized(_ vector: [Double], into buffer: inout [Float], at offset: Int) {
        let length = vector.reduce(0) { $0 + $1 * $1 }.squareRoot()
        guard length > 0 else { return }
        for (i, value) in vector.enumerated() { buffer[offset + i] = Float(value / length) }
    }

    private static func cacheName(language: String, revision: Int, dimension: Int, texts: [String]) -> String {
        // FNV-1a over the phrase list: Swift's `hashValue` is randomly seeded per launch.
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for text in texts {
            for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
            hash = (hash ^ 0x0a) &* 0x100_0000_01b3
        }
        let build = osBuild().replacingOccurrences(of: "/", with: "-")
        return "\(language)-r\(revision)-d\(dimension)-\(build)-\(String(hash, radix: 16)).f32"
    }

    private static func osBuild() -> String {
        var size = 0
        sysctlbyname("kern.osversion", nil, &size, nil, 0)
        var buffer = [UInt8](repeating: 0, count: max(size, 1))
        sysctlbyname("kern.osversion", &buffer, &size, nil, 0)
        return String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
    }

    private static func readCache(_ url: URL, count: Int) -> [Float]? {
        guard let data = try? Data(contentsOf: url), data.count == count * MemoryLayout<Float>.size else { return nil }
        return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }

    private static func writeCache(_ vectors: [Float], to url: URL, directory: URL) {
        // Drop caches for older OS builds or phrase lists of the same language.
        let language = url.lastPathComponent.split(separator: "-").first.map(String.init) ?? ""
        let fm = FileManager.default
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
        for old in (try? fm.contentsOfDirectory(atPath: directory.path)) ?? [] where old.hasPrefix(language + "-") {
            try? fm.removeItem(at: directory.appendingPathComponent(old))
        }
        let data = vectors.withUnsafeBufferPointer { Data(buffer: $0) }
        try? data.write(to: url, options: .atomic)
    }
}
