# macOS System Settings Research 01: Appearance, Desktop & Dock, Wallpaper, Screen Saver, Control Center & Menu Bar

**Target:** macOS 27 (Darwin 27.0, build 26A428), with 13 to 26 relevant.
**Scope:** General (About excluded), Appearance, Desktop & Dock (incl. Mission Control), Wallpaper, Screen Saver, Control Center & Menu Bar.

## Intro and method

Each setting was assessed for the best mechanism: public API, `defaults` key, AppleScript, terminal tool, private API, or deep-link only.

- **Local verification (read-only, no writes):** `defaults read` on `NSGlobalDomain`, `com.apple.dock`, `com.apple.WindowManager`, `com.apple.controlcenter`, `com.apple.menuextra.clock`, `com.apple.universalaccess`, `com.apple.screensaver`, `com.apple.spaces`. These confirmed the key names and types listed below as present on this Mac (values noted). They do not prove the behavior of each key on macOS 27.
- **Private framework check:** `/System/Library/PrivateFrameworks` contains `SkyLight.framework`, `Wallpaper.framework`, `AppearancePreferencesFramework.framework`, `SystemDesktopAppearance.framework`. On macOS 11+ the binaries live in the dyld shared cache, so `nm` on the files on disk returned nothing. Private symbol names below are therefore **unverified** unless marked otherwise.
- **Web sources:** the search results were noisy and often Monterey/Sonoma-era. Keys marked "from memory" were not confirmed by a source fetched in this session.

**Live-apply convention:** "killall Dock" means Dock restart. "Relaunch app" means the app reads the value only at launch or window creation. Unless stated otherwise, a `defaults write` to a `com.apple.*` domain does not apply to a running app until that app or its agent is restarted.

**Root:** None of the settings below need root. All writes are to the per-user domain (or `-currentHost` ByHost) unless noted.

**Local evidence summary (this Mac, read-only):**

| Domain | Relevant keys present (value) |
|---|---|
| NSGlobalDomain | `AppleInterfaceStyle`=Dark, `AppleShowScrollBars`=WhenScrolling, `AppleMiniaturizeOnDoubleClick`=0, `NSGlassDiffusionSetting`=1, `_HIHideMenuBar`=0, `SLSMenuBarUseBlurredAppearance`=1 |
| com.apple.dock | `autohide`=1, `tilesize`=54, `expose-group-apps`=1, `wvous-tr-corner`=2, `wvous-br-corner`=4 (`mru-spaces` absent, so default) |
| com.apple.WindowManager | `GloballyEnabled`=0 (Stage Manager off), `AutoHide`=0, `AppWindowGroupingBehavior`=1, `EnableTiledWindowMargins`=0, `HideDesktop`=1, `StandardHideDesktopIcons`=1, `StandardHideWidgets`=0, `StageManagerHideWidgets`=0 |
| com.apple.controlcenter (user) | `NSStatusItem Visible <Name>` and `NSStatusItem VisibleCC <Name>` per module (Battery, Clock, WiFi, BentoBox-0 = 1; Display, ScreenMirroring, Shortcuts, Item-N = 0), `NSStatusItem Preferred Position <Name>` |
| com.apple.controlcenter (ByHost) | `NowPlaying`=8, `Siri`=8 |
| com.apple.menuextra.clock | `ShowAMPM`=1, `ShowDate`=0, `ShowDayOfWeek`=1 |
| com.apple.screensaver | `tokenRemovalAction`=0 only (no `moduleDict` in user domain, so screen saver config is in ByHost) |
| com.apple.spaces | `SpacesDisplayConfiguration` (Management Mode 1, Main display with 3 spaces) |
| com.apple.universalaccess | `History` dict; the `reduceTransparency` key was not in the visible portion, so it is unconfirmed |

---

## 1. Appearance

| Setting | Mechanism | Specifics (domain / key / type, command, API / symbol) | Root? | Applies live? (and how) | Rating |
|---|---|---|---|---|---|
| Light / Dark (manual) | AppleScript (System Events) | `tell application "System Events" to tell appearance preferences to set dark mode to true` (also `dark mode` read). Needs Automation permission for System Events on first run. Read: `NSGlobalDomain AppleInterfaceStyle` (string `Dark`, absent = Light). | No | Yes. System Events toggles it and all apps repaint. | ✅ |
| Auto appearance (switch by time) | defaults | `NSGlobalDomain AppleInterfaceStyleSwitchesAutomatically` (bool). System Events cannot set the auto mode. | No | Yes for the mode. Apps repaint via `AppleInterfaceThemeChangedNotification` (distributed notification, observe via `DistributedNotificationCenter`). | 🟡 |
| Accent color | defaults | `NSGlobalDomain AppleAccentColor` (int): -1 graphite, 0 red, 1 orange, 2 yellow, 3 green, 4 blue (key absent = blue default), 5 purple, 6 pink. Values taken from community script mapping. | No | Partly. Post `AppleColorPreferencesChangedNotification` (distributed) after write. Running apps update on relaunch in some cases. | 🟡 |
| Highlight color | defaults | `NSGlobalDomain AppleHighlightColor` (string): `"<r> <g> <b> <Name>"`, e.g. `"0.764700 0.976500 0.568600 Green"`. Absent = follows accent. Format from third-party tool notes; not confirmed on macOS 27. | No | Only after notification and relaunch. Not reliable live. | 🟡 |
| Sidebar icon size | defaults | `NSGlobalDomain NSTableViewDefaultSizeMode` (int): 1 small, 2 medium, 3 large. From memory. | No | Relaunch app (Finder restart for Finder). | 🟡 |
| Show scroll bars (Automatic / When scrolling / Always) | defaults | `NSGlobalDomain AppleShowScrollBars` (string): `Automatic` / `WhenScrolling` / `Always`. Local value: `WhenScrolling`. Public read: `NSScroller.preferredScrollerStyle`. | No | Post `NSPreferredScrollerStyleDidChangeNotification` in your own process only. Other apps update on relaunch. | 🟡 |
| Click in the scroll bar (jump to spot vs. next page) | defaults | `NSGlobalDomain AppleScrollerPagingBehavior` (bool; true = jump to spot). From memory, not verified on Tahoe. | No | Relaunch app. | 🟡 |
| Wallpaper tinting (Tahoe "Tint" / Clear vs. Tinted) | None found | Storage undocumented. Tahoe-era wallpaper tinting is not in any source found. | No | Unknown. | 🔴 Deep-link only |
| Icon & widget style (Default / Dark / Clear / Tinted) | None found | Storage undocumented. Not in any source found. | No | Unknown. | 🔴 Deep-link only |
| Liquid Glass / transparency (Reduce Transparency) | defaults (unverified) | Likely `com.apple.universalaccess reduceTransparency` (bool), from an awesome-macOS-command-line list, not Tahoe-specific. Read via public `NSWorkspace.accessibilityDisplayShouldReduceTransparency`. Undocumented hack: `com.apple.SwiftUI.DisableSolarium` (bool, per TidBITS). Do not ship the hack. | No | Apps observe `NSWorkspace.accessibilityDisplayOptionsDidChangeNotification`. System-wide live update needs verification. | 🟡 |

**Appearance notes:** `NSWorkspace.accessibilityDisplayOptionsDidChangeNotification` is public and fires when Reduce Transparency and similar options change. `NSApp.appearance` is public, but it only affects the own app.

---

## 2. Desktop & Dock

| Setting | Mechanism | Specifics (domain / key / type, command, API / symbol) | Root? | Applies live? (and how) | Rating |
|---|---|---|---|---|---|
| Dock size | defaults | `com.apple.dock tilesize` (int, 16 to 128; local 54). | No | `killall Dock`. | 🟡 |
| Magnification on/off and size | defaults | `com.apple.dock magnification` (bool); `com.apple.dock largesize` (int, max 512 via defaults per Terminal guides, slider caps at 128). | No | `killall Dock`. | 🟡 |
| Position on screen | defaults | `com.apple.dock orientation` (string): `left` / `bottom` / `right`. | No | `killall Dock`. | 🟡 |
| Minimize effect | defaults | `com.apple.dock mineffect` (string): `genie` / `scale` / `suck`. | No | `killall Dock`. | 🟡 |
| Automatically hide and show the Dock | defaults | `com.apple.dock autohide` (bool, local 1); `autohide-delay` (float); `autohide-time-modifier` (float). | No | `killall Dock`. | 🟡 |
| Show suggested and recent apps in Dock | defaults | `com.apple.dock show-recents` (bool). From memory, not confirmed on macOS 27. | No | `killall Dock`. | 🟡 |
| Double-click window title bar action | defaults | `NSGlobalDomain AppleActionOnDoubleClick` (string): `Maximize` / `Minimize` / `None`. Legacy `AppleMiniaturizeOnDoubleClick` (bool, local 0). Read per double-click; no restart. | No | Yes for newly double-clicked windows (apps read each event). | 🟡 |
| Prefer tabs when opening documents | defaults (system) / API (own app) | System: `NSGlobalDomain AppleWindowTabbingMode` (string): `always` / `fullscreen` / `manual`. Own app: `NSWindow.tabbingMode` (public, per window). | No | System: relaunch app. Own app: immediate. | 🟡 (own app ✅) |
| Ask to keep changes when closing documents / Close windows when quitting an app | defaults | `NSGlobalDomain NSQuitAlwaysKeepsWindows` (bool) and related Ask-to-keep-changes state. From memory; not verified on macOS 27. Own app: `applicationShouldSaveApplicationState`. | No | Relaunch app. | 🟡 |
| Default web browser | Public API | `NSWorkspace.setDefaultApplication(at:toOpenURLsWithScheme:completionHandler:)` (public, macOS 12+). The system shows a confirmation sheet, so it cannot be silent. | No | Yes, after the user confirms. | ✅ |
| Window tiling / margins (Click wallpaper / Tiled windows margins) | defaults | `com.apple.WindowManager EnableTiledWindowMargins` (bool, local 0). Semantics unverified. | No | Unknown. Needs testing. | 🟡 |
| Stage Manager on/off | defaults | `com.apple.WindowManager GloballyEnabled` (bool, local 0). A Japanese guide reports immediate effect with no killall; Hexnode scripts write it with `defaults write`. | No | Reported immediate; verify on macOS 27. | 🟡 |
| Stage Manager: show desktop widgets / hide widgets | defaults | `com.apple.WindowManager StageManagerHideWidgets` (bool, local 0); `StandardHideWidgets` (bool, local 0). | No | Unverified. Likely needs Dock/WindowServer refresh. | 🟡 |
| Desktop widgets (show / hide) | defaults | `com.apple.WindowManager StandardHideWidgets` (bool, local 0). Mapping from the Tahoe UI not confirmed. | No | Unverified. | 🟡 |
| Click wallpaper to reveal desktop | defaults (unconfirmed mapping) | Candidate keys present locally: `com.apple.WindowManager HideDesktop` (bool, local 1) and `StandardHideDesktopIcons` (bool, local 1). Mapping not confirmed. | No | Unknown. | 🔴 Deep-link (mapping unconfirmed) |
| Mission Control: Automatically rearrange Spaces | defaults | `com.apple.dock mru-spaces` (bool; default true, key absent locally). | No | `killall Dock`. | 🟡 |
| Mission Control: Group windows by application | defaults | `com.apple.dock expose-group-apps` (bool, local 1). Also `com.apple.WindowManager AppWindowGroupingBehavior` (int, local 1). Which one maps to the Tahoe UI is not confirmed. | No | `killall Dock` (for the dock key). Verify on macOS 27. | 🟡 |
| Mission Control: Displays have separate Spaces | defaults | `com.apple.spaces spans-displays` (bool, inverted; default is separate). Key not visible in local dump. From memory. | No | Logout / restart of WindowServer, or log out. | 🟡 |
| Hot Corners | defaults | `com.apple.dock wvous-tl-corner`, `wvous-tr-corner`, `wvous-bl-corner`, `wvous-br-corner` (int, plus `-modifier` int). Action codes: 1 none(disabled), 2 Mission Control, 3 App windows, 4 Desktop, 5 Start screen saver, 6 Disable screen saver, 10 Put display to sleep, 11 Launchpad, 12 Notification Center, 13 Lock screen, 14 Quick Note. Local: tr=2 (Mission Control), br=4 (Desktop). | No | `killall Dock`. | 🟡 |

**Dock and Mission Control notes:** `killall Dock` is the standard way to make Dock keys apply, and it is only a restart of the Dock process. Dock can also be restarted via `launchctl kickstart -k gui/$UID/com.apple.Dock.agent`. Both are unverified on macOS 27.

---

## 3. Wallpaper

| Setting | Mechanism | Specifics (domain / key / type, command, API / symbol) | Root? | Applies live? (and how) | Rating |
|---|---|---|---|---|---|
| Set wallpaper per display | Public API | `NSWorkspace.setDesktopImageURL(_:for: NSScreen, options:)` (AppKit, public since 10.x). Use `NSWorkspace.desktopImageURL(for:)` to read; it can return the wrong file for dynamic or shuffled wallpapers (per source). | No | Yes, immediately. | ✅ |
| Per-Space wallpaper | Private storage / AppleScript | Stored in `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist` (Choices / Files / relative keys, Sonoma-era). Editing it is fragile: keys vary per user. Refresh with `killall WallpaperAgent` (per Jamf thread). AppleScript sets the picture only for the current Space. | No | `killall WallpaperAgent` after editing the store. | 🟡 |
| Dynamic wallpaper (.heic) | Public API | `NSWorkspace.setDesktopImageURL` with a dynamic HEIC file URL (works on macOS 14+ per common use; from memory). | No | Yes. | ✅ |
| Rotate wallpaper (interval, random order) | AppleScript (System Events) | System Events desktop object: `picture rotation`, `change interval`, `random order`, `picture folder`. From memory; verify these properties on macOS 27. | No | Yes. | 🟡 |
| Dynamic / folder wallpaper rotation storage | defaults / Index.plist | `Index.plist` as above. Rotation timing is stored there too. | No | `killall WallpaperAgent`. | 🟡 |

**Wallpaper notes:** `cloud.motorsport.unibo.it` articles claim per-display paths live in `com.apple.desktop.plist`. The `com.apple.desktop` domain does not exist on this Mac (`defaults read` returned "Domain not found"), so do not rely on those articles. The `desktoppicture.db` file mentioned in older sources is not verified on macOS 27. Private calls such as `CGSCopyManagedDisplaySpaces` and `DesktopPictureCopyDisplayForSpace` are used read-only by a developer in a source; these are unverified on macOS 27.

---

## 4. Screen Saver

| Setting | Mechanism | Specifics (domain / key / type, command, API / symbol) | Root? | Applies live? (and how) | Rating |
|---|---|---|---|---|---|
| Choose screen saver module | defaults (ByHost) | `~/Library/Preferences/ByHost/com.apple.screensaver.<UUID>.plist`, key `moduleDict` (dict: `moduleName`, `path`, `type`). Write with `defaults -currentHost write com.apple.screensaver moduleDict -dict ...`. Local user domain has only `tokenRemovalAction`, so the module lives in ByHost. | No | Applies on next screen-saver start. | 🟡 |
| Start after (idle time) | defaults (ByHost) | `defaults -currentHost write com.apple.screensaver idleTime -int <seconds>` (0 = never). | No | Applies when the idle timer resets; no restart needed. | 🟡 |
| Show with clock | defaults (ByHost, unverified) | `com.apple.screensaver showClock` (bool). Not verified on macOS 27. | No | On next start. | 🟡 |
| Own screen-saver module settings | Public API | `ScreenSaverDefaults` (ScreenSaver.framework, public) for the saver bundle's own preferences. Does not change system settings. | No | Yes, for the module. | ✅ (own module only) |

---

## 5. Control Center & Menu Bar

| Setting | Mechanism | Specifics (domain / key / type, command, API / symbol) | Root? | Applies live? (and how) | Rating |
|---|---|---|---|---|---|
| Which modules show in the menu bar | defaults | `com.apple.controlcenter` (user domain): `NSStatusItem Visible <Name>` (int, 0/1) and `NSStatusItem VisibleCC <Name>` (int, 0/1). Names: `Battery`, `Clock`, `WiFi`, `BentoBox-0`, `Display`, `ScreenMirroring`, `Shortcuts`, `Item-N`. Position: `NSStatusItem Preferred Position <Name>` (int). Bluetooth in older macOS: ByHost `com.apple.controlcenter Bluetooth` (int, 18 = show). On Tahoe, moved to System Settings > Menu Bar, so the ByHost key may be stale. | No | `killall ControlCenter` (and SystemUIServer). Unverified. | 🟡 |
| Auto-hide menu bar | defaults (private key) | `NSGlobalDomain _HIHideMenuBar` (bool, local 0). Private symbol `_HIHideMenuBar` in HIToolbox, referenced in an Apple developer thread. Public alternative: `NSApplication.presentationOptions = .autoHideMenuBar` (own app / window only). | No | Unknown; likely needs `killall SystemUIServer` or a relogin. Verify. | 🟡 |
| Auto-hide menu bar (private SkyLight) | Private API (unverified) | `SLSSetMenuBarAutohideEnabled` (name from brief; not found in any source, and not in the local symbol check). Related local key: `NSGlobalDomain SLSMenuBarUseBlurredAppearance` (int, local 1), which is a SkyLight-prefixed key. | No | Unknown. | 🟡 (name unverified) |
| Clock options (format, seconds, day of week, date, AM/PM) | defaults | `com.apple.menuextra.clock`: `ShowAMPM` (bool, local 1), `ShowDate` (int, local 0), `ShowDayOfWeek` (bool, local 1), `ShowSeconds` (bool), `DateFormat` (string), `FlashDateSeparators` (bool), `IsAnalog` (bool). | No | `killall SystemUIServer`. | 🟡 |
| Battery percentage | defaults (unverified location) | `com.apple.controlcenter BatteryShowPercentage` (bool). Source reports it in ByHost `com.apple.controlcenter` (Big Sur era). Not verified on macOS 27; the key is not in the local user dump. | No | `killall ControlCenter`. | 🟡 |
| Menu bar spacing / item padding | defaults | `NSGlobalDomain NSStatusItemSpacing` and `NSStatusItemSelectionPadding` (int, from community reports; not verified). | No | Relaunch of each app (per item). | 🟡 |
| Own status item visibility | Public API | `NSStatusItem.isVisible` (own app's items only). | No | Yes. | ✅ (own items only) |

---

## Caveats

1. **Keys that moved on Tahoe / Sequoia:** Bluetooth menu bar and some Control Center items moved to System Settings > Menu Bar. The ByHost `com.apple.controlcenter` Bluetooth key may be stale. Verify with `defaults read` before and after a toggle in the UI.
2. **Undocumented domains:** `com.apple.WindowManager` and `com.apple.controlcenter` keys are undocumented. Apple does not guarantee them across releases. Keys can appear or disappear.
3. **ByHost domains:** screen saver (`com.apple.screensaver.<UUID>`) and some Control Center keys must be written with `defaults -currentHost`, so a plain `defaults write` silently targets the wrong file.
4. **Sandboxed apps:** writes from a sandboxed app go to its container, not to the user domain. The helper (privileged or not) must write to the user domain via a non-sandboxed process, or use `CFPreferences` with `kCFPreferencesCurrentUser` / `kCFPreferencesAnyHost`.
5. **TCC / Automation:** AppleScript through System Events requires the Automation permission (`kTCCServiceAppleEvents`) for the calling app. Private API and direct plist edits do not need TCC, but the Wallpaper Store may need Full Disk Access on some setups.
6. **Store editing:** `Index.plist` for wallpaper is fragile and per-user. Back up before editing and expect failures across users.
7. **Private symbols:** `SLSSetMenuBarAutohideEnabled` and `SLSSetAppearanceThemeLegacy` were not found in any source or in the local symbol check. Treat them as unverified. Use `dyld_info -exports` or a `dlsym` probe at runtime, with a fallback to the `defaults` key.
8. **Accent color and highlight color** are written as defaults, but the change is only partially live. Verify on macOS 27 before shipping.
9. **Live apply:** no setting here has a single documented "apply now" call for all apps. The common pattern is: write, post the distributed notification where one exists, then restart the owning process (Dock, SystemUIServer, ControlCenter, WallpaperAgent).

---

## Sources

Searches and fetches (web search results, 2026):

- https://www.igeeksblog.com/how-to-hide-show-dock-on-mac/ (Dock keys)
- https://www.intego.com/mac-security-blog/unlock-the-macos-docks-hidden-secrets-in-terminal/amp/ (Dock keys)
- https://www.hexnode.com/mobile-device-management/help/script-to-customize-dock-preferences-on-mac/ (Dock keys)
- https://jogruber.de/blog/how-to-speed-up-the-animations-of-a-hidden-macos-dock (autohide timing)
- https://appleworld.today/2026/06/how-to-adjust-the-system-accent-color-in-macos-tahoe/ (accent color, Tahoe)
- https://alexwlchan.net/projects/scripts/commits/6a24beb4a99482575f418009fea2eecb6cd7fdb1/ (accent color mapping and notifications)
- https://pypi.org/project/osx-colors/ (accent / highlight color format)
- https://support.apple.com/guide/mac-help/MCHLP1225/11.0/mac/11.7.1 (scroll bar setting, UI)
- https://www.tomsguide.com/computing/macos/you-can-reduce-liquid-glass-transparency-on-macos-tahoe-heres-how (Reduce Transparency)
- https://www.macworld.com/article/2858361/how-to-reduce-the-liquid-glass-transparency-effect-in-macos-tahoe.html (Reduce Transparency)
- https://tidbits.com/2025/10/09/how-to-turn-liquid-glass-into-a-solid-interface/ (DisableSolarium hack)
- https://pxlnv.com/linklog/tahoe-reduce-transparency/ (Oakley via eclecticlight: Reduce Transparency changes in 26.3)
- https://www.junian.dev/blog/macos-disable-liquid-glass/ (Liquid Glass disable)
- https://community.jamf.com/t5/jamf-pro/trouble-with-self-service-policy-to-set-wallpaper-macos-sonoma/m-p/307301 (Index.plist editing)
- https://mjtsai.com/blog/?p=47460 (wallpaper APIs)
- https://archagon.net/blog/2018/05/02/a-native-art-gallery-for-your-mac/ (per-display wallpaper history)
- https://github.com/adaonder/wallpaper (CLI wallpaper tool reference)
- https://cloud.motorsport.unibo.it/article/the-definitive-guide-to-customizing-your-mac-desktop-wallpaper (cited only to flag the com.apple.desktop.plist claim as unreliable)
- https://www.tenable.com/audits/items/CIS_Apple_macOS_13.0_Ventura_v2.0.0_L1.audit:ed7e40ca35f80ff5b67db6c60394520d (Bluetooth menu bar key, ByHost value 18)
- https://www.hexnode.com/mobile-device-management/help/script-to-show-bluetooth-menu-on-status-bar-of-macos-devices.md (Bluetooth key values)
- https://community.jamf.com/t5/jamf-pro/big-sur-bluetooth-menu-no-longer-exists/m-p/223145 (Bluetooth key history)
- https://support.apple.com/en-bh/guide/beats/aside/devc57f9b1fb/26/web/26 (Bluetooth in menu bar, Tahoe location)
- https://github.com/arpandaze/NoMenuBar (menu bar auto-hide, no private key)
- https://developer.apple.com/forums/thread/761204 (menu bar auto-hide, `_HIHideMenuBar` mention)
- https://www.idownloadblog.com/2023/01/17/how-to-hide-show-menu-bar-mac/ (menu bar auto-hide)
- https://www.hexnode.com/mobile-device-management/help/script-to-enable-disable-stage-manager-on-mac/ (Stage Manager `GloballyEnabled`, `AutoHide`)
- https://forum.latenightsw.com/t/stage-manager-control-from-applescript/4303 (Stage Manager via AppleScript)
- https://developer.apple.com/forums/thread/719087 (Stage Manager detection in AppKit)

From memory (not fetched in this session, verify before shipping): `NSWorkspace.setDesktopImageURL(_:for:options:)`, `NSWorkspace.setDefaultApplication(at:toOpenURLsWithScheme:completionHandler:)`, `NSWorkspace.accessibilityDisplayShouldReduceTransparency`, `NSApplication.presentationOptions`, `ScreenSaverDefaults`, `NSStatusItem.isVisible`, Hot Corner action codes, `AppleInterfaceThemeChangedNotification` and `AppleColorPreferencesChangedNotification`, and the System Events appearance and desktop AppleScript properties.
