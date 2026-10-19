import Foundation

/// Where a search result leads: a pane, optionally a tab of its `PrefTabView` and a sidebar item.
struct SettingLocation: Hashable, Codable, Sendable {
    var pane: String
    var tab: String?
    var section: String?
}

/// The searchable settings, loaded from the bundle:
///
/// - `SearchCatalog.json`: language-independent list of settings (`id`, `pane`, `tab`, `section`).
/// - `SearchPhrasings.<lang>.json`: per language a title, many alternative phrasings per setting id, and stopwords.
///   English is required and complete; other languages may cover only some settings.
///
/// The languages used are the user's preferred languages that have a phrasing file, plus English.
struct SearchCatalog: Sendable {
    struct Setting: Sendable {
        let id: String
        let location: SettingLocation
        /// Title per language code.
        let titles: [String: String]
    }

    /// One searchable text: a setting's title or one of its phrasings, in one language.
    struct Phrase: Sendable {
        let setting: Int
        let language: String
        let text: String
        let isTitle: Bool
    }

    struct Language: Sendable {
        let code: String
        let stopwords: Set<String>
    }

    let settings: [Setting]
    let phrases: [Phrase]
    /// Active languages in preference order (English is always included, last unless preferred).
    let languages: [Language]

    func title(of setting: Int) -> String {
        let titles = settings[setting].titles
        for language in languages {
            if let title = titles[language.code] { return title }
        }
        return titles["en"] ?? settings[setting].id
    }

    func index(of id: String) -> Int? { settings.firstIndex { $0.id == id } }

    func phrasings(of setting: Int, language: String) -> [String] {
        phrases.filter { $0.setting == setting && $0.language == language && !$0.isTitle }.map(\.text)
    }

    func stopwords(for language: String) -> Set<String> {
        languages.first { $0.code == language }?.stopwords ?? []
    }

    // MARK: - Loading

    private struct CatalogFile: Decodable {
        struct Entry: Decodable {
            let id: String
            let pane: String
            let tab: String?
            let section: String?
        }
        let settings: [Entry]
    }

    private struct PhrasingFile: Decodable {
        struct Entry: Decodable {
            let title: String
            let phrasings: [String]
        }
        let language: String
        let stopwords: [String]
        let settings: [String: Entry]
    }

    enum LoadError: Error, CustomStringConvertible {
        case missing(String)
        case unknownSetting(language: String, id: String)
        case missingEnglish(id: String)

        var description: String {
            switch self {
            case .missing(let file): return "Missing search resource \(file)"
            case .unknownSetting(let language, let id): return "SearchPhrasings.\(language).json has unknown setting \(id)"
            case .missingEnglish(let id): return "SearchPhrasings.en.json has no entry for \(id)"
            }
        }
    }

    /// Language codes that have a phrasing file in `directory`.
    static func availableLanguages(in directory: URL) -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return files.compactMap { name in
            guard name.hasPrefix("SearchPhrasings."), name.hasSuffix(".json") else { return nil }
            return String(name.dropFirst("SearchPhrasings.".count).dropLast(".json".count))
        }
    }

    /// Picks the phrasing languages for the user: preferred languages with a file (matched by full code, then by
    /// language code, e.g. "de-AT" → "de"), followed by English.
    static func activeLanguages(available: [String], preferred: [String]) -> [String] {
        var result: [String] = []
        for identifier in preferred {
            let code = identifier.replacingOccurrences(of: "_", with: "-")
            let base = String(code.split(separator: "-").first ?? Substring(code))
            if let match = available.first(where: { $0 == code }) ?? available.first(where: { $0 == base }),
               !result.contains(match) {
                result.append(match)
            }
        }
        if !result.contains("en") { result.append("en") }
        return result
    }

    static func load(from directory: URL = Bundle.main.resourceURL!,
                     preferredLanguages: [String] = Locale.preferredLanguages) throws -> SearchCatalog {
        let decoder = JSONDecoder()
        let catalogURL = directory.appendingPathComponent("SearchCatalog.json")
        guard let catalogData = try? Data(contentsOf: catalogURL) else { throw LoadError.missing("SearchCatalog.json") }
        let catalog = try decoder.decode(CatalogFile.self, from: catalogData)

        let codes = activeLanguages(available: availableLanguages(in: directory), preferred: preferredLanguages)
        var files: [PhrasingFile] = []
        for code in codes {
            let url = directory.appendingPathComponent("SearchPhrasings.\(code).json")
            guard let data = try? Data(contentsOf: url) else { throw LoadError.missing(url.lastPathComponent) }
            files.append(try decoder.decode(PhrasingFile.self, from: data))
        }

        let ids = Set(catalog.settings.map(\.id))
        for file in files {
            if let unknown = file.settings.keys.first(where: { !ids.contains($0) }) {
                throw LoadError.unknownSetting(language: file.language, id: unknown)
            }
        }
        if let english = files.first(where: { $0.language == "en" }),
           let missing = catalog.settings.first(where: { english.settings[$0.id] == nil }) {
            throw LoadError.missingEnglish(id: missing.id)
        }

        var settings: [Setting] = []
        var phrases: [Phrase] = []
        for (index, entry) in catalog.settings.enumerated() {
            var titles: [String: String] = [:]
            for file in files {
                guard let localized = file.settings[entry.id] else { continue }
                titles[file.language] = localized.title
                phrases.append(Phrase(setting: index, language: file.language, text: localized.title, isTitle: true))
                for text in localized.phrasings {
                    phrases.append(Phrase(setting: index, language: file.language, text: text, isTitle: false))
                }
            }
            settings.append(Setting(id: entry.id,
                                    location: SettingLocation(pane: entry.pane, tab: entry.tab, section: entry.section),
                                    titles: titles))
        }

        let languages = files.map { file in
            Language(code: file.language, stopwords: Set(file.stopwords.map { SearchText.fold($0) }))
        }
        return SearchCatalog(settings: settings, phrases: phrases, languages: languages)
    }
}
