# macOS Settings clone: feasibility overview

Research target: macOS 27.0 (build 26A428). Detailed per-setting tables (mechanism, `defaults` key, CLI, private symbol, root requirement, live-apply behaviour, sources) are in the numbered files:

| File | Covers |
|---|---|
| [00-architecture-and-mechanisms.md](00-architecture-and-mechanisms.md) | Deep links (full pane-ID table for this Mac), embedding Apple panes, applying `defaults` live, privileged helper, profiles, private APIs, prior art |
| [01-appearance-desktop-dock.md](01-appearance-desktop-dock.md) | Appearance, Desktop & Dock, Mission Control, Hot Corners, Wallpaper, Screen Saver, Control Center / Menu Bar |
| [02-displays-power-lockscreen.md](02-displays-power-lockscreen.md) | Displays, Night Shift, Energy/Battery, Lock Screen, Startup Disk |
| [03-sound-bluetooth-network.md](03-sound-bluetooth-network.md) | Sound, Bluetooth, Network / Wi‑Fi / VPN, Firewall |
| [04-keyboard-mouse-trackpad-printers.md](04-keyboard-mouse-trackpad-printers.md) | Keyboard, shortcuts, input sources, Mouse, Trackpad, Game Controllers, Printers |
| [05-language-time-spotlight-siri-notifications-focus-screentime.md](05-language-time-spotlight-siri-notifications-focus-screentime.md) | Language & Region, Date & Time, Spotlight, Siri/AI, Notifications, Focus, Screen Time |
| [06-privacy-security-users-loginitems.md](06-privacy-security-users-loginitems.md) | Privacy (TCC), Gatekeeper, FileVault, Touch ID, Users & Groups, Login Items, Extensions, Profiles |
| [07-sharing-timemachine-update-storage-about.md](07-sharing-timemachine-update-storage-about.md) | Sharing services, AirDrop/Handoff, Time Machine, Software Update, Storage, About |
| [08-accessibility.md](08-accessibility.md) | All Accessibility subsections |
| [09-accounts-icloud-misc.md](09-accounts-icloud-misc.md) | Apple Account, iCloud, Family, Internet Accounts, Wallet, Game Center, Headphones |

Legend for individual settings: ✅ public and stable API, CLI or AppleScript · 🟡 works through an undocumented `defaults` key, private API or root CLI (fragile, verify per OS release) · 🔴 not feasible; deep-link to System Settings only.

---

## 1. Headline conclusions

1. **Roughly two-thirds of all settings can be changed directly.** Across the pane files there are about 150 ✅ and 280 🟡 marks versus 190 🔴 (approximate: a few rows carry two marks). The 🟡 bulk is mostly plain `defaults` keys, which work but are undocumented.
2. **Every pane can at least be opened.** 51 of 52 System Settings extensions on this Mac accept `x-apple.systempreferences:<bundle-id>` (table in 00 §1.3). Each tile in the clone can therefore fall back to "Open in System Settings…" for anything it can't do natively.
3. **Apple's own pane UI cannot be embedded.** The panes are ExtensionKit `.appex` bundles hosted through the private `com.apple.Settings.extension.ui` extension point. Hosting them needs private entitlements a third party can't get. The legacy `.prefPane` bundles are stubs that only provide ID mappings. Every pane has to be reimplemented.
4. **The app needs a privileged helper.** pmset, networksetup writes, socketfilterfw, systemsetup, `/Library/Preferences/com.apple.loginwindow`, `sharing`, `launchctl` for system services, lpadmin, dscl/sysadminctl and tmutil all need root. Use `SMAppService.daemon` plus XPC. The app can't be sandboxed or ship on the Mac App Store.
5. **The app needs TCC grants for itself:** Full Disk Access (some universalaccess/TCC reads, `systemsetup -setremotelogin`, DoNotDisturb DB, tmutil), Accessibility (posting keystrokes, e.g. Zoom/VoiceOver toggles), and Automation → System Events (appearance via AppleScript).
6. **Privacy & Security, Apple Account/iCloud, Screen Time and Focus are effectively read-only or link-only.** TCC grants for other apps need `com.apple.private.tcc.manager`, so they're impossible. The same goes for Lockdown Mode, Advanced Data Protection, Background-item toggles and most iCloud toggles. Screen Time on macOS is MDM-only (FamilyControls is iOS-only).
7. **Most `defaults` keys need a "kick" to apply:** `killall Dock`, `killall SystemUIServer` / `ControlCenter`, a distributed notification such as `AppleInterfaceThemeChangedNotification`, `activateSettings -u` (still present in `SystemAdministration.framework/Resources`), or logout for HID/language keys. Where a live private API exists (SkyLight, CoreBrightness, IOHID), it's usually the better choice. Always write through `CFPreferences`/`UserDefaults(suiteName:)`, never by editing plist files, and remember ByHost (`-currentHost`) domains.

### Private symbols verified on this Mac (`dyld_info -exports` on the shared cache)

The pane agents couldn't see into the dyld shared cache and marked these "unverified". I checked them and all of these **are exported on macOS 27**:

| Framework | Symbols | Enables |
|---|---|---|
| SkyLight | `SLSSetAppearanceThemeLegacy`, `SLSSetAppearanceThemeNotifying`, `SLSSetAppearanceThemeSwitchesAutomatically`, `SLSGet…` | Light/Dark/Auto, live |
| SkyLight | `SLSSetMenuBarAutohideEnabled` / `SLSGetMenuBarAutohideEnabled` | Auto-hide menu bar, live |
| SkyLight | `SLSSetCursorScale` / `SLSGetCursorScale` | Accessibility pointer size, live |
| SkyLight | `SLSIsSymbolicHotKeyEnabled`, `SLSGetSymbolicHotKeyValue…` (setter counterparts are expected next to them) | System keyboard shortcuts |
| DisplayServices | `DisplayServicesGetBrightness`, `DisplayServicesSetBrightness`, `…Smooth`, `…WithType` | Built-in / Apple display brightness |
| CoreBrightness | `CBBlueLightClient`, `CBTrueToneClient`, `KeyboardBrightnessClient` (ObjC classes) | Night Shift, True Tone, keyboard backlight |
| IOBluetooth | `IOBluetoothPreferenceGetControllerPowerState` / `…SetControllerPowerState` | Bluetooth on/off |
| UniversalAccess | `UAInvertColorsUserInitiatedSetEnabled` | Invert colours |

This moves True Tone and keyboard backlight from 🔴 to 🟡: the classes exist, but their method signatures still need class-dumping.

---

## 2. Pane-by-pane verdict (old System Preferences layout)

Verdict: **🟢 Full**: nearly everything can be done natively · **🟡 Mostly**: most settings native, a few deep-links · **🟠 Partial**: core features native, lots of deep-links · **🔴 Display/link only**: show state, send the user to System Settings to change it.

### Personal
| Pane | Verdict | Native | Deep-link only | Main mechanisms |
|---|---|---|---|---|
| General / Appearance | 🟡 | Light/Dark/Auto, accent & highlight colour, sidebar icon size, scroll bars, click-in-scroll-bar, default browser, tabs, close windows on quit | Wallpaper tinting, icon & widget style/tint | SkyLight `SLSSetAppearanceTheme*`, NSGlobalDomain `AppleAccentColor`/`AppleHighlightColor`/`AppleShowScrollBars`, `NSWorkspace.setDefaultApplication` |
| Desktop & Dock (+ Mission Control, Hot Corners, Stage Manager) | 🟢 | All Dock options, minimize effect, recents, Stage Manager, widgets on desktop, tiling, Mission Control options, Hot Corners, separate Spaces | "Click wallpaper to reveal desktop" (key unconfirmed) | `com.apple.dock` + `killall Dock`, `com.apple.WindowManager`, `com.apple.spaces` (logout) |
| Wallpaper & Screen Saver | 🟡 | Per-display wallpaper, dynamic HEIC, screen saver module & idle time, clock | Rotating/Apple aerial selection details | `NSWorkspace.setDesktopImageURL`, ByHost `com.apple.screensaver` |
| Control Center / Menu Bar | 🟡 | Module visibility, menu bar autohide, clock format, battery % | Some Tahoe-era items moved; verify keys | ByHost `com.apple.controlcenter`, `NSStatusItem Visible*`, `SLSSetMenuBarAutohideEnabled`, `com.apple.menuextra.clock` |
| Siri & Apple Intelligence | 🔴 | Read state only | Enable, voice, Apple Intelligence, ChatGPT | Deep-link |
| Spotlight | 🟠 | Indexing per volume, category order/visibility | Privacy exclusions (fragile, root), "help Apple improve" | `mdutil` (root), `com.apple.Spotlight orderedItems` |
| Language & Region | 🟡 | Languages order, region, calendar, units, temperature, first weekday, 24h, per-app language | Live Text | NSGlobalDomain `AppleLanguages`/`AppleLocale`/`AppleMeasurementUnits`/`AppleICUForce24HourTime`; new processes only, UI language needs logout |
| Notifications | 🟠 | Read per-app settings, show previews | Per-app alert style/badge/sound writes (undocumented `com.apple.ncprefs` flags bitmask; feasible only after reverse-engineering) | `com.apple.ncprefs` |
| Focus | 🔴 | Toggle a Focus via a pre-made Shortcut (`shortcuts run`), read Focus status | Modes, schedules, allowed people/apps | Shortcuts, `INFocusStatusCenter`; DND DB needs FDA |
| Internet Accounts | 🔴 | List accounts (Accounts.framework), remove | Add accounts, service toggles | Deep-link |
| Passwords | 🔴 | — | Now a separate app | Open Passwords.app |
| Users & Groups | 🟠 | List/add/delete users, admin flag, groups, guest, auto-login, login-window options | User picture (partly), password change UI | `sysadminctl`, `dscl`, `dseditgroup`, loginwindow keys, kcpassword (all root; auto-login blocked with FileVault on) |
| Accessibility | 🟠 | Reduce motion/transparency, increase contrast, invert, grayscale, differentiate without colour, button shapes, pointer size, Sticky/Slow Keys, Mouse Keys, Zoom (keystroke), Full Keyboard Access, captions (read) | VoiceOver config, Voice Control, Switch Control, Personal Voice, Live Speech, Live Captions, Eye Tracking, system voice | `com.apple.Accessibility` (most display keys live here on 27, not `com.apple.universalaccess`), `com.apple.universalaccess` (may need FDA), `SLSSetCursorScale`, `UAInvertColorsUserInitiatedSetEnabled`, posted shortcuts |
| Screen Time | 🔴 | — | Everything (MDM-only on macOS) | Deep-link |
| Login Items & Extensions | 🟠 | Read BTM items, own login item, Finder/Share/QuickLook extension enable/disable | Per-item "Allow in background" toggles | `SMAppService`, `pluginkit -e use/ignore`, `sfltool dumpbtm` (root, read) |
| Privacy & Security | 🔴 | Read Gatekeeper, FileVault and Lockdown status; turn Gatekeeper on; FileVault on/off (root + credentials); own-app permission status | All TCC grants for other apps, "Open Anyway", Gatekeeper off (15+), Lockdown Mode, ADP, accessory approval | `spctl`, `fdesetup`; deep-links with `?Privacy_*` anchors |

### Hardware
| Pane | Verdict | Native | Deep-link only | Main mechanisms |
|---|---|---|---|---|
| Displays | 🟡 | Resolution/HiDPI modes, refresh rate, arrangement, mirroring, main display, colour profile, rotation, brightness (built-in + DDC), Night Shift | HDR toggle, auto-brightness, Sidecar, AirPlay display, Universal Control, XDR presets; True Tone 🟡 pending class-dump | CoreGraphics `CGConfigure*` (public), ColorSync, DisplayServices, CoreBrightness `CBBlueLightClient`, IOAVService DDC |
| Sound | 🟢 | Output/input device, volume, balance, mute, input level, alert device/volume/sound, UI sounds, startup chime, sample rate | — | CoreAudio (public), `com.apple.sound.beep.*`, `nvram StartupMute` (root) |
| Keyboard | 🟡 | Key repeat/delay, fn behaviour, F-keys, keyboard navigation, modifier remap, input sources, text substitutions, auto-correct, shortcuts | Backlight-off timeout; dictation details | NSGlobalDomain keys (logout) or IOHID live, `hidutil` (non-persistent → LaunchAgent), TIS API, `com.apple.symbolichotkeys` + SkyLight |
| Mouse | 🟢 | Tracking, scrolling, natural scrolling, secondary click, double-click, acceleration | — | NSGlobalDomain `com.apple.mouse.scaling` etc., IOHID for live |
| Trackpad | 🟢 | Tap to click, tracking, click pressure, force click, all gestures, three-finger drag | — | `com.apple.AppleMultitouchTrackpad` + `com.apple.driver.AppleBluetoothMultitouch.trackpad` (values 0–3 undocumented) |
| Printers & Scanners | 🟡 | Add/remove printers, default printer, paper size, sharing, scanning | Scanner TCC access | `lpadmin`, `lpoptions`, `cupsctl` (root), ImageCaptureCore |
| Battery / Energy | 🟡 | Sleep timers, display sleep, wake for network, Power Nap, auto-restart, schedules, Low Power Mode | Optimized charging, optimized video streaming | `pmset` (root; `lowpowermode`/`powermode` undocumented) |
| Startup Disk | 🟡 | Choose startup volume | — | `bless --setBoot` / `systemsetup` (root; Apple Silicon needs interactive auth) |
| Game Controllers | 🔴 | List controllers (GameController.framework) | Remapping | Deep-link |

### Internet & Wireless
| Pane | Verdict | Native | Deep-link only | Main mechanisms |
|---|---|---|---|---|
| Apple Account / iCloud | 🔴 | Show signed-in state, iCloud Drive status, quota (private) | Sign in/out, all sync toggles, Private Relay, Hide My Email | `ubiquityIdentityToken`, `brctl`; deep-link |
| Family Sharing | 🔴 | — | Everything | Deep-link |
| Wallet & Apple Pay | 🔴 | List passes (own) | Cards, default card | Deep-link |
| Network / Wi‑Fi / VPN | 🟡 | Wi‑Fi power/join/scan, known networks, service order, IPv4/IPv6/DHCP/manual, DNS, search domains, proxies, MTU, locations, Ethernet | Private Wi‑Fi address, limit IP tracking, low data mode, 802.1X (fragile); VPN creation needs the NE entitlement | CoreWLAN, SystemConfiguration `SCPreferences` (root), `networksetup`; SSID reads need Location permission |
| Firewall | 🟢 | On/off, block all, stealth, per-app rules, allow signed apps | — | `/usr/libexec/ApplicationFirewall/socketfilterfw` (root) |
| Bluetooth | 🟡 | On/off, list, connect/disconnect, pair/unpair | Rename, AirPods settings | IOBluetooth (public + `IOBluetoothPreferenceSetControllerPowerState`), `blueutil` approach |
| Sharing (+ AirDrop & Handoff) | 🟡 | Computer/host name, File Sharing + shares, Remote Login, Remote Apple Events, Printer Sharing, Content Caching, AirPlay Receiver, AirDrop visibility, Handoff | Screen Sharing / Remote Management full control (kickstart limited since 12.1), Internet Sharing UI parity | `scutil --set`, `sharing`, `launchctl`, `systemsetup` (FDA), `AssetCacheManagerUtil`, `com.apple.sharingd`, `com.apple.controlcenter AirplayRecieverEnabled` |
| Software Update | 🟡 | List/download/install updates, automatic check/download/install toggles, beta enrollment | — | `softwareupdate`, `/Library/Preferences/com.apple.SoftwareUpdate`, `com.apple.commerce`, `seedutil` (root) |
| Touch ID & Password | 🔴 | Read enrolled state | Enrol fingers, usage toggles | `bioutil` (read); deep-link |

### System
| Pane | Verdict | Native | Deep-link only | Main mechanisms |
|---|---|---|---|---|
| Date & Time | 🟢 | Auto time, time server, time zone (auto/manual), 24h, clock options | — | `systemsetup` (root), NSGlobalDomain, `com.apple.menuextra.clock` |
| Time Machine | 🟡 | Destinations, enable/disable, start/stop, exclusions, status, latest backup | Backup frequency, encrypt existing destination | `tmutil` (root, FDA for some) |
| Lock Screen | 🟡 | Screen saver idle, display-off timers, login-window list vs name, message, power buttons, hints | Large clock; "require password" is profile-only on modern macOS | ByHost screensaver, `pmset`, loginwindow keys (root) |
| Profiles | 🟠 | List profiles, guided install (opens Settings for approval) | Silent install/removal | `profiles -P`, `open x.mobileconfig` |
| Storage | 🟠 | Volume capacity/usage, empty Trash | Per-category breakdown, recommendations | `URLResourceValues` volume keys, `diskutil` |
| About | 🟢 | Model, chip, memory, macOS, serial, displays, storage, System Report | AppleCare coverage | `sysctl`, IOKit, `system_profiler` |
| Transfer or Reset | 🔴 | — | Erase All Content, Migration | Deep-link |
| CDs & DVDs | 🟡 | Insert actions | — | `com.apple.digihub` |

### Tally
- **🟢 Full (7):** Desktop & Dock, Sound, Mouse, Trackpad, Firewall, Date & Time, About
- **🟡 Mostly (16):** Appearance, Wallpaper/Screen Saver, Control Center, Language & Region, Displays, Keyboard, Printers, Battery, Startup Disk, Network, Bluetooth, Sharing, Software Update, Time Machine, Lock Screen, CDs & DVDs
- **🟠 Partial (7):** Spotlight, Notifications, Users & Groups, Accessibility, Login Items, Profiles, Storage
- **🔴 Display/link only (12):** Siri/AI, Focus, Internet Accounts, Passwords, Screen Time, Privacy & Security, Game Controllers, Apple Account/iCloud, Family, Wallet, Touch ID, Transfer/Reset

The "old System Preferences" grid works well for this: Hardware and System are almost entirely native. The weak spots cluster in account- and privacy-related panes, which can be designed as "status + Open in System Settings" tiles.

---

## 3. Recommended architecture (from 00)

```
SettingsApp (AppKit/SwiftUI, Developer ID, hardened runtime, not sandboxed)
 ├─ Pane modules, one per tile, each declaring: settings[], each with
 │     read()/write()/applyKick, rating, minOS/maxOS, deepLinkFallback
 ├─ Backends
 │   ├─ PublicAPIBackend      CoreGraphics, CoreAudio, CoreWLAN, IOBluetooth, TIS, NSWorkspace, ColorSync
 │   ├─ DefaultsBackend       CFPreferences (+ ByHost) and a "kick" registry (killall Dock, notifications, activateSettings -u)
 │   ├─ PrivateAPIBackend     dlopen/dlsym SkyLight, DisplayServices, CoreBrightness, UniversalAccess; probe at launch, hide UI if a symbol is missing
 │   ├─ AppleScriptBackend    System Events (needs Automation permission)
 │   └─ HelperClient (XPC) ─▶ PrivilegedHelper (SMAppService.daemon, root)
 │                               pmset, networksetup/SCPreferences, socketfilterfw, systemsetup, sysadminctl/dscl,
 │                               launchctl, sharing, tmutil, softwareupdate, lpadmin, bless, /Library/Preferences writes
 └─ DeepLinker  x-apple.systempreferences:<id>[?anchor]  (IDs in 00 §1.3)
```

Key rules:
- **Feature-detect at runtime, never by OS version alone.** Probe each private symbol with `dlsym`, and read back each `defaults` key after writing. Show the deep-link button if either check fails.
- **Snapshot before writing** so users can revert. Several keys, for example the iCloud Optimize toggle, silently revert or misbehave.
- Allowlist helper commands strictly (fixed verbs + validated args, never arbitrary shell); a root helper is a big attack surface.

---

## 4. Caveats on this research

- It was done by fast research agents, mostly from web sources written for macOS 10.14–15. **Very little was write-tested on macOS 27.** Key names were often confirmed to *exist* locally via `defaults read`, but not that writing them has an effect.
- Before building each pane, change the setting in System Settings and diff `defaults read` before/after (and `-currentHost`) to confirm the key and its value encoding on 27.
- Deep-link pane IDs come straight from this Mac's extension Info.plists and are reliable. Anchors (`?Privacy_Camera` etc.) are community-sourced and need testing.
- Method signatures for the ObjC private classes (CBBlueLightClient, CBTrueToneClient, KeyboardBrightnessClient) need class-dumping from the shared cache (e.g. `ipsw dyld` / `dsdump`).
