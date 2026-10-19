# System Preferences Classic

A recreation of the classic (Mojave-era) System Preferences window for current macOS, written in Swift/SwiftUI.
The icon grid uses macOS's own settings icons (`com.apple.graphic-icon.*`). Each pane changes settings directly where
macOS allows it, and offers "Open in System Settings…" for everything else.

```sh
xcodegen generate
xcodebuild -project MacOSSettings.xcodeproj -scheme MacOSSettings -derivedDataPath build/main build
open "build/main/Build/Products/Debug/System Preferences Classic.app"
```

Requires macOS 14+ (classic in-content tabs need macOS 15+). The app isn't sandboxed. Settings that need root ask
for an administrator password, and macOS remembers it for about 5 minutes. See `DEVELOPING.md` for the architecture,
and `research/` for how every setting was investigated.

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

- Panes were built from the research and checked visually with `./snapshot.sh`. To avoid changing this Mac's settings
  during development, **no write path has been exercised yet**: every toggle, slider and admin action still needs a
  manual test.
- Many `defaults` keys are undocumented, and some aren't set on this Mac (e.g. key repeat, several trackpad and clock
  keys), so whether macOS 27 picks them up still needs confirming.
- The Bluetooth pane triggers the Bluetooth permission prompt the first time it opens. It hasn't been snapshotted.
- In snapshots the selected tab of a tab view renders as a blank white pill (offscreen capture of the glass segmented
  control); check this in the live app.
