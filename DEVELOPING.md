# Developing Preferences Classic

A Swift/SwiftUI recreation of the classic (Mojave-era) System Preferences window on top of today's macOS.
Feasibility research for every setting is in `research/` (start with `research/README.md`).

## Build & look at it

```sh
xcodegen generate                      # only needed after adding/removing files
xcodebuild -project MacOSSettings.xcodeproj -scheme MacOSSettings -derivedDataPath build/main build
./snapshot.sh /tmp/snaps general,dock  # renders panes to PNG (no Screen Recording permission needed)
```

`snapshot.sh` launches the app with `-snapshot <dir> -panes <ids>`; it opens each pane, waits 2.5 s for
`.task` loaders, saves `<id>.png`, and quits. Pane ids are in `MacOSSettings/App/PaneRegistry.swift`;
`grid` is the icon view. `DERIVED=build/other ./snapshot.sh …` uses another build folder. Items can also be
`search:<query>` (renders the results dropdown), `setting:<catalog id>` (opens a search result and captures the spotlight;
`-settingWait 2` for slow panes) or `ask:<query>`
(lets Apple Intelligence pick).

```sh
xcodebuild -project MacOSSettings.xcodeproj -scheme MacOSSettings -derivedDataPath build/main test
```

runs `MacOSSettingsTests`, which checks the search catalog against the pane sources (see Search below).

## Layout

| Path | What |
|---|---|
| `App/` | App entry, `AppModel` (navigation/search/errors), `PaneRegistry` (all tiles), grid, window, search dropdown, snapshotter |
| `Search/` | Settings search: catalog loading, lexical index, embeddings, ranking, Apple Intelligence picker (see Search below) |
| `App/AppSettings*.swift` | The app's own Settings window: global shortcut, ⌥ + media keys, open at login (`SMAppService`); `AppActivation.show(pane:tab:)` brings the window back |
| `Resources/` | `SearchCatalog.json`, `SearchPhrasings.<lang>.json` |
| `Core/Prefs.swift` | `Prefs.get/bool/value/set/remove` over CFPreferences (`Prefs.global` = NSGlobalDomain, `host: .current` = ByHost) |
| `Core/SystemKick.swift` | `Kick` — what to do after writing a key: `.dock`, `.systemUIServer`, `.controlCenter`, `.finder`, `.windowManager`, `.activateSettings`, `.notify("Name")`. `Kick.apply([...])` |
| `Core/Shell.swift` | `Shell.run(path, args)` (sync, quick reads), `await Shell.runAsync(...)`, `Shell.runAdmin(cmd)` / `Shell.runAdminReporting(cmd)` (root via password prompt, cached ~5 min), `Shell.quote(_:)`, `Shell.appleScript(_:)` |
| `Core/PrivateAPI.swift` | dlsym wrappers: dark mode, auto appearance, menu bar autohide, cursor scale, display brightness, Bluetooth power; `NightShift.shared` |
| `Core/HotKeys.swift` | `GlobalHotKey` (Carbon `RegisterEventHotKey`, no permission), `MediaKeyInterceptor` (CGEvent tap on `NX_SYSDEFINED`, needs Accessibility), `KeyShortcut` |
| `Core/DeepLink.swift` | `DeepLink.open(paneID, anchor:)`, `DeepLink.openPrivacy("Privacy_Camera")` |
| `UI/Components.swift` | Building blocks — see below |
| `Panes/*Pane.swift` | One file per tile. `GeneralPane` and `DockPane` are the reference implementations |

### UI building blocks (`UI/Components.swift`)

- `PrefForm { … }` — classic right-aligned label column (SwiftUI `Form` with `.formStyle(.columns)`). Controls with a
  title (`Toggle("…")`, `Picker("Label:", …)`) go straight in; use `PrefRow("Label:") { custom }` for anything else.
  `Section { }` groups checkboxes under one label column, `Divider()` separates groups.
- `DefaultsToggle(title:domain:key:host:defaultValue:inverted:kicks:onChange:)` — checkbox bound to a bool key.
- `DefaultsPicker(title:domain:key:host:defaultValue:options:style:kicks:)` — `options: [(value?, "Label")]`,
  `nil` value removes the key. `style: .menu / .radio / .radioHorizontal / .segmented`.
- `DefaultsSlider(title:domain:key:defaultValue:range:step:minLabel:maxLabel:storeAsInt:transform:inverseTransform:kicks:)`
  — writes when the drag ends.
- `LabeledSlider(title:value:range:…onCommit:onLiveChange:)` — for live values (volume, brightness).
- `PrefBox("Title") { }` group box · `InfoRow("Label:", value)` · `StatusDot(on, "On")` · `NoteText("…")`
- `SystemSettingsLink(title:paneID:anchor:detail:)` — row with an "Open…" button for things we can't change.
- `UnsupportedBanner("…")` — lock-icon banner explaining a pane is read-only/link-only.
- `AsyncContent(load: { await … }) { value, reload in … }` — spinner, then content; call `reload()` after changes.
- Errors: `AppModel.shared.showError("…")`.

The window footer already has "Open in System Settings…" for the pane's `settingsID`, so panes don't need their own.

## Conventions

- Window width is 668 pt; pane content gets 20 pt padding. Keep each pane ≲ 560 pt tall. Use classic tabs
  (`PrefTabView { X().prefTab("Title") … }`, e.g. Keyboard/Text/Shortcuts) when a pane has more than that. Don't use
  SwiftUI's `TabView`: on macOS 26+ it moves into the toolbar or collapses to a single segment.
- Sidebar panes add `.prefSection { title in … }` to their list so search results can select an item.
- Mirror the classic pane's labels and layout where possible (US English, "Label:" with a trailing colon).
- **Loading must never write.** Read state in `onAppear`/`.task`; only write in response to user actions.
  Never trigger an admin prompt, TCC prompt (location, Bluetooth, camera…), or `killall` just by opening a pane.
  The one known exception is the Bluetooth pane: `IOBluetoothDevice.pairedDevices()` needs Bluetooth access, so it
  asks the first time the pane opens. The README and the website FAQ say so; update them if this changes.
- Prefer, in order: public API → `defaults` key + kick → CLI → private API (via `PrivateAPI`/dlsym, guarded so a
  missing symbol hides the control) → `SystemSettingsLink`. Be honest in the UI: if something can't be done, show a
  link rather than a control that silently does nothing.
- Root-only commands go through `Shell.runAdminReporting(...)` from a button/toggle action, with every dynamic
  argument passed through `Shell.quote`. Reflect the new state by re-reading afterwards.
- Run slow commands (`softwareupdate -l`, `system_profiler`, `tmutil`) with `await Shell.runAsync` inside `.task`/`AsyncContent`.
- Pane files may contain any number of private helper types; prefix nothing, but keep them `private`/`fileprivate`
  so files don't collide.

## Search

`AppModel.searchText` → `SettingsSearch` (state for the dropdown in `App/SearchResultsView.swift`) →
`SettingsSearchEngine`, which ranks catalog entries by `max(lexical, 0.85 × semantic)`:

- `SearchCatalog.json` lists every searchable setting: `id` (`<pane>.<name>`, the pane-level entry is just `<pane>`),
  `pane`, `tab` (exact `.prefTab` title or null) and `section` (exact sidebar item title or null). It has no text.
- `SearchPhrasings.<lang>.json` has, per setting id, the result `title` and `phrasings` (lowercase, 15–25 per setting:
  synonyms, problem descriptions, names from Windows / newer macOS, technical terms), plus `stopwords` that queries
  and phrasings ignore. English is required and must cover every id; other languages may cover a subset.
- `LexicalIndex` matches query words against phrasing words (prefixes for the word being typed, endings, 1–2 typos),
  weighted by rarity. `SemanticIndex` compares `NLEmbedding.sentenceEmbedding` vectors; they're built on first launch
  and cached in `~/Library/Caches/com.terhechte.MacOSSettings/SearchEmbeddings`, keyed by language, embedding
  revision, OS build and a hash of the phrasings, so editing the JSON rebuilds them automatically.
- `SettingPicker` (FoundationModels, macOS 26+) gets the question and the top 8 candidates, and uses a
  `DynamicGenerationSchema` with `anyOf` so it can only return one of their ids or "none". Never put the whole
  catalog in the prompt; the on-device context is ~4K tokens.
- Opening a result sets `AppModel.pendingTab` / `pendingSection` / `pendingHighlight`; `PrefTabView` and
  `.prefSection` select the tab and sidebar item when the pane appears, and the control marked with
  `.searchTarget("<id>")` scrolls into view and gets a spotlight (dimmed pane, accent ring) for ~2.5 s
  (`UI/SearchSpotlight.swift`). Put `.searchTarget` on the whole row (the `Toggle`, `Picker`, `PrefRow`, …), on the
  button that opens a sheet for settings inside sheets, and on the container for grouped entries.
- The same tag makes the control bookmarkable (context menu + orange dot, `Search/Bookmarks.swift`, stored as ids in
  this app's own defaults under `Bookmarks`). Use `.searchTarget("<id>", bookmarkable: false)` when the view only
  stands in for the setting (a sheet's button carrying several ids, a category list) or repeats on every list row.
  Bookmarked ids get `SettingsSearchEngine.bookmarkBoost` in search. The toolbar popover is `App/BookmarksView.swift`;
  snapshots render it with the `bookmarks` item, and `-Bookmarks '(id, id)'` presets bookmarks without saving them.

**When you change a pane**, update `SearchCatalog.json` and `SearchPhrasings.en.json` (new settings, renamed tabs or
sidebar items), tag new controls with `.searchTarget`, and run the tests: they fail when an entry points at a missing
pane, tab or sidebar item, a pane or tab has no entry, or a control entry isn't tagged exactly once.

**Adding a language**: copy `SearchPhrasings.en.json` to `SearchPhrasings.<code>.json` (e.g. `de`, `pt-BR`), set
`language`, translate `stopwords`, and write titles and phrasings in that language. Don't translate the English
phrasings word for word; write how people would phrase the setting in that language. Ids must exist in
`SearchCatalog.json`. Missing ids fall back to English. The app uses the user's preferred languages that have a file,
plus English. `NLEmbedding` has sentence models for en, de, fr, es, it and pt. Other languages get lexical search
and the Ask row only.

## App settings and background mode

`AppSettings` stores the app's own options in its defaults (`GlobalShortcut`, `TakeOverOptionMediaKeys`). When either is
on, `applicationShouldTerminateAfterLastWindowClosed` returns false and the app stays running; `AppActivation.show`
reopens the window through the `openWindow` action captured in `MainView`. Accessibility is only requested when the
user turns on the ⌥ + media keys option; the settings window polls every 2 s so a grant takes effect without a relaunch.
TCC ties the grant to the code signature, so with ad-hoc signed debug builds it may have to be granted again after a
rebuild. Snapshots skip `AppSettings.activate()`; items `settings` (renders the window) and `close` (closes and
reopens the main window) exist for checking this.

## Welcome guide and permissions

`App/WelcomeView.swift` is a sheet shown once (`WelcomeGuideShown` in this app's defaults; not in snapshot or test
runs) and from Help › Welcome Guide. `App/Permissions.swift` reads the Bluetooth (`CBManager.authorization`), Location
and Automation (`AEDeterminePermissionToAutomateTarget` for System Events) states without prompting; each `request…`
runs only from an "Allow…" button. When adding a feature that needs a new TCC permission, add a row there and the
usage-description key in `project.yml` (and, if the hardened runtime requires one, an entitlement in `MacOSSettings/MacOSSettings.entitlements`). Snapshot items `welcome1`…`welcome3` render the pages. Permission states in
snapshot runs reflect the launching terminal's grants, not the app's.

## Releasing

Where things are:

- **Code**: https://github.com/terhechte/classic-preferences (public, MIT). Each release is a tag `v<version>` with a
  GitHub release that has exactly one asset, `Preferences.dmg`.
- **Website**: https://ben.terhech.de/classic/, built from `website/2-desktop/` (see its README). Every download button
  fetches `https://github.com/terhechte/classic-preferences/releases/latest/download/Preferences.dmg`, so the asset name
  must never change and the newest release must not be a draft or pre-release.
- **Version**: `MARKETING_VERSION` (shown as "1.0") and `CURRENT_PROJECT_VERSION` (build number, a plain integer that
  goes up by one every release) in `project.yml`, plus `version` in `website/2-desktop/site.toml`, which the website
  shows. `release.sh` stops if the app's version and `site.toml` differ. `Info.plist` is generated by `xcodegen` from
  `project.yml`; don't edit versions there.
- **Signing**: Developer ID Application: Benedikt Terhechte (76VT9VZ6GK), from the login keychain; notarization uses the
  `my-signer` keychain profile (`xcrun notarytool store-credentials` made it). Release builds use the hardened runtime
  and `MacOSSettings/MacOSSettings.entitlements`; a new TCC-protected feature may need an entitlement there (see
  "Welcome guide and permissions"). Local Debug builds stay ad-hoc signed without the hardened runtime, so the unit
  tests can load into the app.

Steps for a new release:

1. Make sure the tests pass (`xcodebuild … test`, see the top of this file) and the working tree is clean.
2. Raise `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `project.yml` and `version` in
   `website/2-desktop/site.toml`. If the minimum macOS version or features changed, update `text/en.toml` (and any
   translations) and the README too. Run `xcodegen generate`, then commit and push.
3. Write release notes in a file outside the repo (e.g. the scratchpad): what's new, what's fixed, "Requires macOS 15
   Sequoia or later", and how to install (open the disk image, drag Preferences to Applications). Look at
   `gh release view v1.0` for the tone. `git log v<previous>..HEAD` lists what changed.
4. `RELEASE_NOTES=<notes file> ./release.sh --publish`. It builds Release for Intel and Apple Silicon, signs, notarizes
   and staples the app, packs `build/release/Preferences.dmg`, signs, notarizes and staples that, then creates and
   pushes the tag `v<version>` and runs `gh release create` with the disk image. Notarization takes a few minutes per
   submission (two submissions); give the command a 10-minute timeout. Without `--publish` it stops after making the
   disk image; `NOTARIZE=false ./release.sh` only signs, for trying the script out.
5. Check the release: download
   `https://github.com/terhechte/classic-preferences/releases/latest/download/Preferences.dmg` and run
   `spctl --assess --type open --context context:primary-signature -v Preferences.dmg`; it must say
   "Notarized Developer ID". It should be byte-for-byte `build/release/Preferences.dmg`.
6. Deploy the website: `website/2-desktop/deploy.sh` (`-n` for a dry run). It needs the owner's SSH key for the
   `clawmaster` host, so an agent's shell often can't run it; ask the owner to run it. Afterwards
   `curl -s https://ben.terhech.de/classic/ | grep -c "Version <version>"` should find the new version.

When something goes wrong:

- **Notarization rejected**: `release.sh` prints Apple's log. Usually a missing entitlement, a nested binary that isn't
  signed, or an expired certificate. Fix it and run the script again; nothing has been published yet at that point.
- **The tag push fails** (an agent's SSH key agent can be flaky): the tag already exists locally, so don't rerun
  `release.sh --publish` (it refuses an existing tag). Push it with `git push origin v<version>` (retry, or use
  `https://github.com/terhechte/classic-preferences.git` as the remote), then run
  `gh release create v<version> build/release/Preferences.dmg --verify-tag --title "Preferences Classic <version>"
  --notes-file <notes file>`.
- **A broken release went out**: don't delete the tag. Fix the bug and release the next version; if it's serious,
  mark the broken one as a pre-release on GitHub meanwhile so `releases/latest` points at the previous one.
