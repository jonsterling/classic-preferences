import Foundation
import Testing
@testable import MacOSSettings

/// Keeps the search catalog (`Resources/SearchCatalog.json` + `SearchPhrasings.*.json`) in sync with the UI.
struct SearchCatalogTests {
    static let sourceRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("MacOSSettings")
    static let resources = sourceRoot.appendingPathComponent("Resources")
    static let catalog = try! SearchCatalog.load(from: resources, preferredLanguages: ["en"])

    /// Pane id → source of the file defining the pane's view (parsed from `PaneRegistry.swift`).
    static let paneSources: [String: String] = {
        let registry = try! String(contentsOf: sourceRoot.appendingPathComponent("App/PaneRegistry.swift"), encoding: .utf8)
        let panes = try! Regex(#"pane\("(\w+)".*?\{ (\w+)\(\) \}"#).dotMatchesNewlines()
        var viewSources: [String: String] = [:]
        let paneDirectory = sourceRoot.appendingPathComponent("Panes")
        for file in try! FileManager.default.contentsOfDirectory(atPath: paneDirectory.path) {
            let source = try! String(contentsOf: paneDirectory.appendingPathComponent(file), encoding: .utf8)
            for match in source.matches(of: try! Regex(#"struct (\w+): View"#)) {
                viewSources[String(match.output[1].substring!)] = source
            }
        }
        var result: [String: String] = [:]
        for match in registry.matches(of: panes) {
            result[String(match.output[1].substring!)] = viewSources[String(match.output[2].substring!)]
        }
        return result
    }()

    /// Panes whose `.prefTab` calls are inside sheets, not top-level tabs a search result could select.
    static let sheetTabPanes: Set<String> = ["network"]

    @MainActor
    @Test func everyPaneHasAnEntry() {
        let paneEntries = Set(Self.catalog.settings.filter { $0.id == $0.location.pane }.map(\.id))
        for pane in PaneRegistry.all {
            #expect(paneEntries.contains(pane.id), "No pane-level search entry for \(pane.id)")
        }
    }

    @MainActor
    @Test func entriesPointAtExistingPanesTabsAndSections() throws {
        for setting in Self.catalog.settings {
            let location = setting.location
            #expect(PaneRegistry.pane(id: location.pane) != nil, "\(setting.id): unknown pane \(location.pane)")
            let source = try #require(Self.paneSources[location.pane], "No source for pane \(location.pane)")
            if let tab = location.tab {
                #expect(source.contains(".prefTab(\"\(tab)\""), "\(setting.id): pane \(location.pane) has no tab \"\(tab)\"")
            }
            if let section = location.section {
                #expect(source.contains("\"\(section)\"") && source.contains(".prefSection"),
                        "\(setting.id): pane \(location.pane) has no selectable sidebar item \"\(section)\"")
            }
        }
    }

    @Test func everyTabHasAnEntry() {
        for (pane, source) in Self.paneSources where !Self.sheetTabPanes.contains(pane) {
            for match in source.matches(of: try! Regex(#"\.prefTab\("([^"]+)""#)) {
                let tab = String(match.output[1].substring!)
                #expect(Self.catalog.settings.contains { $0.location.pane == pane && $0.location.tab == tab },
                        "Tab \"\(tab)\" of \(pane) has no search entry")
            }
        }
    }

    /// Entries for a pane, tab or sidebar item as a whole; every other entry is a control tagged with `.searchTarget`.
    static func isContainer(_ setting: SearchCatalog.Setting) -> Bool {
        let title = setting.titles["en"]
        let location = setting.location
        return setting.id == location.pane
            || (location.tab != nil && location.section == nil && title == location.tab)
            || (location.section != nil && title == location.section)
    }

    @Test func everyControlEntryIsTaggedOnce() throws {
        let tagPattern = try Regex(#"\.searchTarget\("([^"]+)""#)
        for (pane, source) in Self.paneSources {
            let tags = source.matches(of: tagPattern).map { String($0.output[1].substring!) }
            let controls = Self.catalog.settings.filter { $0.location.pane == pane && !Self.isContainer($0) }.map(\.id)
            for id in controls {
                #expect(tags.filter { $0 == id }.count == 1, "\(id) should be tagged exactly once with .searchTarget in \(pane)'s source")
            }
            for tag in Set(tags).subtracting(controls) {
                #expect(Bool(false), ".searchTarget(\"\(tag)\") in \(pane)'s source is not a control entry of that pane")
            }
        }
    }

    @Test func idsAreUniqueAndPrefixedWithTheirPane() {
        var seen = Set<String>()
        for setting in Self.catalog.settings {
            #expect(seen.insert(setting.id).inserted, "Duplicate id \(setting.id)")
            #expect(setting.id == setting.location.pane || setting.id.hasPrefix(setting.location.pane + "."),
                    "\(setting.id) should start with its pane id \(setting.location.pane)")
        }
    }

    @Test func languageSelection() {
        let available = ["en", "de", "pt-BR"]
        #expect(SearchCatalog.activeLanguages(available: available, preferred: ["de-AT", "en-US"]) == ["de", "en"])
        #expect(SearchCatalog.activeLanguages(available: available, preferred: ["pt-BR"]) == ["pt-BR", "en"])
        #expect(SearchCatalog.activeLanguages(available: available, preferred: ["fr-FR"]) == ["en"])
    }

    @Test func semanticSimilarityAloneCannotProduceVisibleResults() throws {
        struct Similarity: SearchSimilarityProvider {
            let setting: Int
            func similarities(for query: String) -> [Int: Double] { [setting: 1] }
        }
        let engine = SettingsSearchEngine(catalog: Self.catalog)
        let id = "energy.power-adapter"
        engine.semantic = Similarity(setting: try #require(Self.catalog.settings.firstIndex { $0.id == id }))
        for query in ["xyzzyqq", "xyzzyqq d"] {
            #expect(engine.search(query, boosted: [id]).isEmpty)
            #expect(engine.candidates(for: query).first?.id == id)
        }
    }

    @Test func singleLetterPrefixKeepsResultsOnTopic() {
        let engine = SettingsSearchEngine(catalog: Self.catalog)
        let hits = engine.search("input d", boosted: ["energy.power-adapter", "keyboard.input-sources"])
        #expect(hits.first?.id == "sound.input-device")
        #expect(!hits.contains { $0.id == "energy.power-adapter" || $0.id == "keyboard.input-sources" })
    }

    @Test(arguments: ["input", "output"])
    func deviceTitleRanksAboveBookmarkedTab(direction: String) {
        let engine = SettingsSearchEngine(catalog: Self.catalog)
        let tab = "sound.\(direction)"
        for suffix in ["dev", "device"] {
            let hits = engine.search("\(direction) \(suffix)", boosted: [tab], limit: 1)
            #expect(hits.first?.id == "\(tab)-device")
        }
    }

    @Test(arguments: ["default web", "web default", "default web br"])
    func specificSearchExcludesPartialMatches(query: String) {
        let engine = SettingsSearchEngine(catalog: Self.catalog)
        let hits = engine.search(query, boosted: ["printers.default-printer"])
        #expect(hits.map(\.id) == ["general.default-web-browser"])
    }

    @Test(arguments: [
        ("monitor", "displays"),
        ("nigh shift", "displays.night-shift"),
        ("screen too yellow", "displays.night-shift"),
        ("taskbar", "dock"),
        ("wifi", "network"),
        ("caps lock", "keyboard.modifier-keys"),
        ("what is my ip address", "network.ip-address"),
        ("computer name", "sharing.computer-name"),
        ("turn off startup sound", "sound.startup-sound"),
        ("hot corners", "missioncontrol.hot-corners"),
        ("dis", "displays"),
    ])
    func lexicalSearchFindsSetting(query: String, expected: String) {
        let engine = SettingsSearchEngine(catalog: Self.catalog)
        let top = engine.search(query, useSemantic: false).prefix(3).map(\.id)
        #expect(top.contains(expected), "\"\(query)\" → \(top)")
    }
}

@MainActor
@Test func openingSearchResultKeepsQueryForReturnToGrid() throws {
    let model = AppModel()
    defer { model.searchText = "" }
    model.searchText = "display"
    let hit = try #require(SettingsSearch.shared.results.first)
    model.open(setting: hit.setting)
    // Losing focus can commit the same query after the result opens.
    model.searchText = "display"
    #expect(model.currentID != nil)
    #expect(model.searchText == "display")
    #expect(!model.isSearching)

    model.showAll()
    #expect(model.isSearching)
    #expect(model.matchingPaneIDs.contains(SettingsSearch.shared.catalog.settings[hit.setting].location.pane))
}
