# Preferences Classic

A recreation of the classic (Mojave-era) System Preferences window for current macOS, written in Swift/SwiftUI.
The app itself is called **Preferences** (Dock, menu bar, Spotlight); its main window is titled "Preferences (Classic)".
The icon grid uses macOS's own settings icons (`com.apple.graphic-icon.*`). Each pane changes settings directly where
macOS allows it, and offers "Open in System Settings…" for everything else.

```sh
xcodegen generate
xcodebuild -project MacOSSettings.xcodeproj -scheme MacOSSettings -derivedDataPath build/main build
open "build/main/Build/Products/Debug/Preferences.app"
```

Requires macOS 15+. The app isn't sandboxed. Settings that need root ask
for an administrator password, and macOS remembers it for about 5 minutes. See `DEVELOPING.md` for the architecture,
and `research/` for how every setting was investigated.

## Search

The search field finds individual settings, not just panes, and opens them at the right tab or sidebar item. It
understands other wordings ("monitor", "screen too yellow", "taskbar"), unfinished words and typos:

1. **Phrasings**: 377 settings with ~20 alternative phrasings each (`MacOSSettings/Resources/SearchPhrasings.en.json`),
   matched word by word, with rare words weighted higher.
2. **On-device embeddings**: `NLEmbedding` sentence vectors catch queries that share no words with any phrasing. They're
   computed on first launch (~15 s in the background) and cached per OS build.
3. **Apple Intelligence** (macOS 26+, when enabled): for sentence-like queries an "Ask" row lets the on-device model
   pick the best of the top 8 candidates, e.g. "how do I stop my Mac from sleeping when I close the lid". The model
   can only answer with one of those candidates.

Other languages can be added as `SearchPhrasings.<lang>.json` (see `DEVELOPING.md`).

Opening a result spotlights the control.

**Bookmarks**

Right-click (or Control-click) a pane icon in the grid or a setting inside a pane and choose "Add to Bookmarks".
Bookmarked panes and settings get a small orange dot, appear under the bookmark button in the toolbar, and rank
first in search.

## Welcome guide

On first launch a short guide explains the app and offers the optional permissions (Bluetooth, Location for the Wi-Fi
name, Automation of System Events) and the app's shortcuts. Nothing is requested until you click "Allow…". Reopen it
from Help › Welcome Guide.

## App settings (⌘,)

- **Open this app**: a global shortcut that brings the app to the front from anywhere (no permission needed).
- **⌥ + media keys**: ⌥ + brightness / volume / keyboard-light keys open Displays, Sound and Keyboard here instead
  of in System Settings. Needs Accessibility access (asked for when you turn it on).
- **Open at login**.

While a shortcut is on, closing the window leaves the app running in the background.

## What each pane can do

✅ native · 🔒 admin password · ↗ opens System Settings

| Pane | Native | Linked out |
|---|---|---|
| General | Light/Dark/Auto (live), accent & highlight color, sidebar size, scroll bars, default browser, tabs, window restore | — |
| Desktop & Screen Saver | Wallpaper per display, scaling, folder/picture chooser; screen saver module, start after, clock | Downloadable (.madesktop) wallpapers |
| Dock & Menu Bar | All Dock options, title-bar double-click, menu bar auto-hide | — |
| Mission Control | Spaces options, group by app, Stage Manager, Hot Corners | Click wallpaper to reveal desktop |
| Language & Region | Languages order, region, calendar, first weekday, temperature, units, 24-hour, preview | — |
| Security & Privacy | Gatekeeper/FileVault status, Firewall on/off + options 🔒 | Gatekeeper changes, FileVault, every privacy permission ↗ |
| Spotlight | Indexing status, enable/disable, rebuild 🔒 | Result categories, privacy ↗ |
| Notifications | List of apps registered for notifications | Per-app settings, Focus ↗ |
| Displays | Resolution / scaled modes, refresh rate, brightness (built-in & Apple displays), Night Shift, mirroring | Arranging displays ↗ |
| Energy Saver | Display sleep, prevent sleep, disk sleep, wake for network, Power Nap, auto-restart, Low Power Mode, schedule 🔒 | Optimized charging ↗ |
| Keyboard | Key repeat/delay, fn keys, 🌐 key, keyboard navigation, text substitutions, system shortcuts, input sources | Modifier keys, text replacements, app shortcuts ↗ |
| Mouse | Tracking, scrolling, double-click speed, natural scrolling, secondary click | — |
| Trackpad | Tap to click, click pressure, force click, secondary click, scroll/zoom gestures, most "More Gestures" | Swipe between full-screen apps ↗ |
| Printers & Scanners | Printer list/details, default printer, paper size, sharing 🔒, remove 🔒, add (opens Add Printer) | Scanners ↗ |
| Sound | Alert sound & volume, UI sounds, volume feedback, startup chime 🔒, output/input device, balance, volumes, mute | — |
| Startup Disk | Volumes with macOS, current boot volume | Changing it on Apple Silicon ↗ (Intel: native 🔒) |
| iCloud | Signed-in state, services list | All changes ↗ |
| Internet Accounts | — | Everything ↗ |
| Software Update | Version, check for updates, automatic update options 🔒 | Installing updates ↗ |
| Network | Locations 🔒, services with status, IP/DNS details, Wi-Fi on/off, DHCP/manual & DNS 🔒 | Wi-Fi name needs Location permission |
| Bluetooth | Power on/off, paired devices, connect/disconnect | Pairing/removing ↗ |
| Extensions | All app extensions by type, enable/disable | — |
| Sharing | Computer name 🔒, AirDrop, Remote Login / File Sharing / Remote Apple Events / Printer Sharing / Content Caching 🔒 | Screen Sharing, Remote Management, Internet/Media/Bluetooth Sharing ↗ |
| Users & Groups | Users list & details, guest user 🔒, login window options 🔒 | Add/remove users, passwords ↗ |
| Screen Time | — | Everything ↗ (MDM-only on macOS) |
| Siri | Status | All changes ↗ |
| Date & Time | Live clock, network time 🔒, time zone 🔒, menu bar clock format | — |
| Time Machine | Destination & status, back up automatically 🔒, back up now 🔒, exclusions 🔒 | Selecting disks ↗ |
| Accessibility | Display options (checked after writing), pointer size (live), captions, zoom shortcut, flash screen | VoiceOver, Spoken Content, Switch Control, … ↗ |

## Status / caveats

- Every pane has been tested by hand, but this is a one-person project and macOS has a lot of settings that change
  between versions, so expect bugs. If a setting doesn't stick or does something unexpected, please
  [open an issue](https://github.com/terhechte/classic-preferences/issues). "Open in System Settings…" is always there
  as a way out.
- Many `defaults` keys are undocumented, so a macOS update can quietly make one stop working.
- **Permission prompts**: the Bluetooth pane asks for Bluetooth access the first time it opens (macOS won't list paired
  devices without it). Location (for the Wi-Fi name) and Automation of System Events are asked for only from an
  "Allow…" button (in the pane or the welcome guide) or when a setting needs them, and Accessibility only when you turn
  on the ⌥ + media keys option.

## License

MIT, see `LICENSE`. Preferences Classic is an independent project and is not affiliated with or endorsed by Apple Inc.
The app reads the pane icons from macOS at runtime. Apple's icons in the website's images (`website/2-desktop/images/`)
remain Apple's and aren't covered by this license.
