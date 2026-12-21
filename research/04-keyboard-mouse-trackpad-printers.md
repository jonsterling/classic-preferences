# Keyboard, Mouse, Trackpad, Game Controllers, Printers: mechanisms for a third-party app

Research for implementing these System Settings panes outside System Settings, targeting macOS 27 (Darwin 27) with notes for 13 to 26.

**Confidence note.** Web search coverage for this area was thin. Several keys below are marked UNVERIFIED: they come from memory or from partial sources and must be confirmed on a real machine with `defaults read` before/after toggling the setting in System Settings. Local read-only checks were run on this Mac (macOS 27.0, build 26A428); results are noted inline. No system settings were changed.

**Rating legend.** ✅ public and stable. 🟡 works via `defaults`, a private API, or an undocumented mechanism; may need restart/logout. 🔴 not feasible; deep-link only.

**Global facts that apply to every row**

- Per-user `defaults` writes need no root. Changes take effect for new processes; `cfprefsd` caches values, so `killall cfprefsd` (plus the affected app) is often needed. Several settings only fully apply after logout.
- `hidutil property --set` runs in the user session and needs no root. It does not persist across reboot.
- `lpadmin`, `cupsctl` and printer add/remove require root, so they belong in a privileged helper (SMJobBless / SMAppService daemon).
- `x-apple.systempreferences:` deep links (from memory, verify on macOS 27): `com.apple.Keyboard-Settings.extension`, `com.apple.Mouse-Settings.extension`, `com.apple.Trackpad-Settings.extension`, `com.apple.Print-Scan-Settings.extension`, `com.apple.Game-Controller-Settings.extension`.
- `activateSettings -u` (`/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings`) exists on this Mac (confirmed locally). Its flags are undocumented; it is used in community scripts to apply some preferences without logout. Treat it as unsupported and test it per macOS version.
- Local values observed (read-only): `com.apple.mouse.scaling` = 2, `com.apple.scrollwheel.scaling` = 1, `com.apple.swipescrolldirection` = 1 (natural). `KeyRepeat`, `InitialKeyRepeat`, `AppleKeyboardUIMode`, `com.apple.HIToolbox AppleFnUsageType`, `com.apple.mouse.doubleClickThreshold` are NOT set (system default in use). Trackpad domains exist, see Trackpad table.

---

## Keyboard

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Key repeat rate | (b) `defaults write -g KeyRepeat -int N` (NSGlobalDomain). Live alternative: (e) IOHID `HIDKeyRepeat` via IOHIDSetParameter (private-ish) | Sources use `1` (fastest in UI range is ~2; `1` is below the UI minimum per a dev.classmethod post). Stored as int, units of 15 ms. | No | Defaults: needs logout (sources conflict, some say restart). IOHID: live, undocumented | 🟡 |
| Delay until repeat | (b) `defaults write -g InitialKeyRepeat -int N` | Example value `10` (about 150 ms per one source). Units of 15 ms. | No | Same as above | 🟡 |
| Adjust keyboard brightness in low light | (e) Private: CoreBrightness keyboard brightness client (exact class name UNVERIFIED). Community tools (`kbrightness`, `mac-brightnessctl`) talk to IOKit / `AppleHIDKeyboardEventDriverV2`; backlight value is a 0-4095 int per MacRack | No (IOKit user client) | Yes (live) | Private API, may break per release; not MAS-compatible | 🟡 |
| Keyboard backlight off after inactivity | UNVERIFIED. Probably same CoreBrightness/IOKit path as above, timeout key not identified | No | Unknown | Not identified; deep-link fallback | 🔴 |
| Press 🌐/fn key to ... | (b) `defaults write com.apple.HIToolbox AppleFnUsageType -int N`. Value names per nix-darwin: do nothing, change input source, show emoji and symbols, start dictation (numeric mapping UNVERIFIED, diff UI to confirm). Not set on this Mac | No | nix-darwin docs say restart required | 🟡 |
| Use F1-F12 as standard function keys | (b) UNVERIFIED key, believed to be `com.apple.keyboard.fnState` (bool) in NSGlobalDomain. Diff `defaults read` to confirm | No | Unknown; likely needs app/session restart | 🟡 |
| Keyboard navigation (Tab moves focus) | (b) `defaults write -g AppleKeyboardUIMode -int N` (sources use 2 for "all controls", 3 for mathias' setting; meanings UNVERIFIED). Not set on this Mac | No | Apps read on launch; logout safest | 🟡 |
| Modifier key remapping (global) | (d) `hidutil property --set '{"UserKeyMapping":[{"HIDKeyboardModifierMappingSrc":0x7000000e0,"HIDKeyboardModifierMappingDst":0x7000000e3}]}'`. Documented in Apple TN2450. Read with `hidutil property --get UserKeyMapping` (returns null here). Keys are 0x700000000 | usage IDs | No | Yes, immediate. Not persistent: re-apply at login via LaunchAgent (RunAtLoad) | ✅ |
| Modifier key remapping (per keyboard) | (d) hidutil applies to all keyboards. Per-device mapping needs IOHIDEventSystem/IOHIDUserDevice filtering or a driver-level tool (Karabiner-Elements uses a virtual HID driver, which needs a system extension and approval) | Per-device is not in TN2450 | No for hidutil; yes for DriverKit approach | Live | 🟡 |
| App shortcuts (your own app) | (a) `NSMenuItem.keyEquivalent` / `keyEquivalentModifierMask`; not a system setting | Public, you own it | No | Immediate | ✅ |
| App shortcuts (other apps) | (b) `defaults write <bundle-id> NSUserKeyEquivalents -dict "Menu Title" "@$k"` (modifier glyphs: @ cmd, $ shift, ~ option, ^ control) | Per-app; apps read on launch | No | Relaunch target app | 🟡 |
| System symbolic hotkeys (all of them) | (b) `com.apple.symbolichotkeys` key `AppleSymbolicHotKeys` (dict keyed by hotkey ID; each has `enabled` and `value.parameters` = [char, keycode, modifiers]). Read locally: non-empty dict. Hotkey ID mapping (e.g. 64 = Spotlight, 60/61 = input source switching, 118 = Switch to Desktop 1) is from memory, UNVERIFIED. Note: 118 as a virtual key code is F4, not a hotkey ID | No | Plist edit alone often not applied. Options: `activateSettings -u` (undocumented), logout, or (e) live `CGSSetSymbolicHotKeyEnabled` in SkyLight (private; 2009 Register article confirms existence) | 🟡 |
| Input sources: add / remove / select | (a) Text Input Sources (Carbon HIToolbox): `TISCreateInputSourceList`, `TISEnableInputSource`, `TISDisableInputSource`, `TISSelectInputSource`. Enabled list is `com.apple.HIToolbox` AppleEnabledInputSources | No | Yes (TIS). Editing the plist alone is not live | ✅ |
| Switch input source with Caps Lock | (d) `hidutil` map Caps Lock (0x700000039) to F18 (0x70000006D) plus a symbolic hotkey for F18 or ctrl-space; exact combo UNVERIFIED. System option key name UNVERIFIED | No | hidutil live; not persistent | 🟡 |
| Auto-correct | (b) `NSGlobalDomain NSAutomaticSpellingCorrectionEnabled` (bool). NSSpellChecker (a) only reads/checks spelling, does not toggle the global setting | No | Apps read on launch; logout safest | 🟡 |
| Capitalize words automatically | (b) `NSGlobalDomain NSAutomaticCapitalizationEnabled` (bool) | No | Apps read on launch | 🟡 |
| Add period with double-space | (b) `NSGlobalDomain NSAutomaticPeriodSubstitutionEnabled` (bool) | No | Apps read on launch | 🟡 |
| Smart quotes and smart dashes | (b) `NSGlobalDomain NSAutomaticQuoteSubstitutionEnabled`, `NSAutomaticDashSubstitutionEnabled` (bool) | No | Apps read on launch | 🟡 |
| Text replacements | (b) `NSGlobalDomain NSUserDictionaryReplacementItems` (array of dicts with `replace` and `with`). Key name from memory, UNVERIFIED; may sync via iCloud | No | Apps read on launch | 🟡 |
| Dictation on / off | (b) UNVERIFIED: `com.apple.assistant.support` `Dictation Enabled` (bool) | No | Unknown | 🟡 |
| Dictation shortcut | (b) UNVERIFIED key in HIToolbox or assistant domain. Apple Help documents default: press Fn twice | No | Unknown | 🟡 |
| Dictation language | (b) UNVERIFIED key in `com.apple.speech.recognition.AppleSpeechRecognition.prefs` or `com.apple.assistant.backedup`. Dictation may use network; check before shipping | No | Unknown | 🟡 |

## Mouse

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Tracking speed | (b) `defaults write -g com.apple.mouse.scaling -float N` (local value 2). Live: (e) IOHID `HIDPointerAcceleration` via IOHIDSetParameter / IOHIDSetAccelerationWithKey (Apple header IOHIDParameter.h in IOHIDFamily source; 2002 cocoa-dev post says value only read at boot) | Scalar; negative value disables acceleration per some sources | No | Defaults: relaunch or logout. IOHID: live, not persistent | 🟡 |
| Scroll speed | (b) `defaults write -g com.apple.scrollwheel.scaling -float N` (local value 1) | Stored as float | No | Relaunch or logout | 🟡 |
| Natural scrolling | (b) `defaults write -g com.apple.swipescrolldirection -bool true/false` (local true) | Affects mouse and trackpad | No | Likely logout | 🟡 |
| Secondary click (mouse) | (b) UNVERIFIED: `com.apple.AppleMultitouchMouse` `MouseButtonMode` (string, e.g. `TwoButton`) for Magic Mouse. Other mice: per-device HID button mapping (hidutil or IOHID) | No | Unknown | 🟡 |
| Double-click speed | (b) `defaults write -g com.apple.mouse.doubleClickThreshold -float N` (default 0.5 s; not set locally) | Seconds | No | Apps read on launch | 🟡 |
| Smart zoom | (b) Trackpad: `TrackpadTwoFingerDoubleTapGesture` (local 1). Magic Mouse: UNVERIFIED key in `com.apple.AppleMultitouchMouse`, e.g. `MouseOneFingerDoubleTapGesture` | No | Likely logout | 🟡 |
| Pointer acceleration on / off | (e) IOHID `HIDPointerAcceleration` (see tracking speed). (b) UNVERIFIED: `com.apple.mouse.linear` (bool) | No | IOHID live | 🟡 |

## Trackpad

Domains: `com.apple.AppleMultitouchTrackpad` (built-in, local, version 12, has all keys below) and `com.apple.driver.AppleBluetoothMultitouch.trackpad` (Bluetooth, local, version 5). Write both when targeting both. Gesture values: 0 = off, 1 or 2 = on with a sub-option; exact per-value meanings UNVERIFIED for most keys. Determine them by toggling in System Settings and diffing `defaults read`. Apply with `killall cfprefsd` and logout; `launchctl bootout`/`bootstrap` of the user's gesture daemons is used by community scripts (Hexnode) but is unverified on macOS 27.

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Tracking speed | (b) `com.apple.trackpad.scaling` (float, global; UNVERIFIED key name, believed correct) | | No | Relaunch or logout | 🟡 |
| Tap to click | (b) `Clicking` (bool) in both trackpad domains (local 1 in both) | Plus `com.apple.mouse.tapBehavior` (int 1) in NSGlobalDomain and `-currentHost` | No | Logout per community reports; some report `launchctl` restart works | 🟡 |
| Force click and haptic feedback | (b) `ForceSuppressed` (local 1 in `com.apple.AppleMultitouchTrackpad`; semantics UNVERIFIED, verify that 1 means "suppressed" by toggling). Haptic strength: `ActuateDetents` (local 0) | Force Click is a checkbox in Point & Click; haptic detents separate | No | Logout | 🟡 |
| Click pressure | (b) `FirstClickThreshold`, `SecondClickThreshold` (both local 1; 0 light, 1 medium, 2 firm, per common sources) | Also the "Silent clicking" toggle, UNVERIFIED key | No | Logout | 🟡 |
| Secondary click | (b) `TrackpadRightClick` (bool, local 1) and `TrackpadCornerSecondaryClick` (local 0; 2 = bottom-right corner per community sources). Also `com.apple.trackpad.enableSecondaryClick` / `trackpadCornerClickBehavior` (`-currentHost`) | | No | Logout | 🟡 |
| Look up and data detectors | (b) `TrackpadThreeFingerTapGesture` (local 2; 2 = Look up in community sources) | Values UNVERIFIED | No | Logout | 🟡 |
| Swipe between pages | (b) `TrackpadThreeFingerHorizSwipeGesture` (local 2) and/or `TrackpadTwoFingerHorizSwipe` family | Values UNVERIFIED | No | Logout | 🟡 |
| Swipe between full-screen apps | (b) `TrackpadFourFingerHorizSwipeGesture` (local 2) | Values UNVERIFIED | No | Logout | 🟡 |
| Notification Center | (b) `TrackpadTwoFingerFromRightEdgeSwipeGesture` (local 3) | Values UNVERIFIED | No | Logout | 🟡 |
| Mission Control | (b) `TrackpadThreeFingerVertSwipeGesture` (local 2); Dock keys in `com.apple.dock` (`mru-spaces`, etc.) | Values UNVERIFIED | No | Logout / Dock restart | 🟡 |
| App Exposé | (b) `TrackpadFourFingerVertSwipeGesture` (local 2) | Values UNVERIFIED | No | Logout / Dock restart | 🟡 |
| Launchpad | (b) `TrackpadFourFingerPinchGesture` (local 2) and `com.apple.dock showLaunchpadGestureEnabled` (bool). Commented out in mathias' .macos | UNVERIFIED on macOS 27 | No | Dock restart | 🟡 |
| Show desktop | (b) pinch-spread gesture, probably `TrackpadFourFingerPinchGesture` value; UNVERIFIED | | No | Logout | 🟡 |
| Three-finger drag | (b) `TrackpadThreeFingerDrag` (bool, local 0) and `Dragging` (local 0) plus `DragLock` (local 0) | Needs Dragging on for the drag variants | No | Logout | 🟡 |

## Game Controllers

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Controller settings / button mapping / profiles | No public settings API. Framework `GameControllerSettings.framework` and `GameControllerSettingsUI.framework` are private (present on this Mac, locally verified) | Reading controllers (`GameController.framework`, public) is NOT a settings change | No | n/a | 🔴 |

## Printers and Scanners

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Add printer | (d) `lpadmin -p NAME -E -v URI -P PPD -D "desc"` (CUPS, Apple-shipped) | Local printers present: `Brother_MFC_7360N`, `_2`, `_2_2`, `_3` | Yes (privileged helper) | Yes, immediately | ✅ |
| Remove printer | (d) `lpadmin -x NAME` | Aborts any job printing on it | Yes | Yes | ✅ |
| Default printer (system) | (d) `lpadmin -d NAME` | Local default: `Brother_MFC_7360N_2_2` (verified with `lpstat -d`). Per-user default: `lpoptions -d NAME` (no root) | Yes for system | Yes | ✅ |
| Default paper size (per printer) | (d) `lpoptions -p NAME -o media=A4` (user); system default via `lpadmin -o` | Use `lpoptions -p NAME -l` to list valid PPD options. Some PPDs silently ignore options; a MDM "Last Used" default can override lpoptions (EduGeek report) | No (user); yes (system) | Yes for CUPS; the print dialog may still show its own value | 🟡 |
| Share printer | (d) `cupsctl --share-printers` or `lpadmin -p NAME -o printer-is-shared=true` | Changes CUPS server config; opens port 631 | Yes | Yes | 🟡 |
| Scanner use (scan from app) | (a) ImageCaptureCore (`ICDeviceBrowser`, `ICScannerDevice`) | Public API for talking to scanners | No | Yes | ✅ |
| Scanner access permission | No API to grant it; it is a TCC/privacy grant made by the user | Deep-link to Privacy & Security | n/a | n/a | 🔴 |

---

## Notable caveats

1. **Many keys are unverified.** Only the keys marked as local reads (trackpad gesture/click keys, `com.apple.mouse.scaling`, `com.apple.scrollwheel.scaling`, `com.apple.swipescrolldirection`, `AppleMultitouchTrackpad` full key list) are confirmed on this Mac. Everything else needs a before/after `defaults read` diff on macOS 27 before shipping.
2. **Applying changes is the main risk.** Plist writes are often cached by `cfprefsd` and only applied on logout or restart. Sources disagree on which settings need which. Expect to deliver a "logout to apply" fallback.
3. **Hotkeys**: `com.apple.symbolichotkeys` edits are not live. Live control is private (SkyLight `CGSSetSymbolicHotKeyEnabled`), so it can break on any release.
4. **hidutil persistence**: remaps vanish at reboot; re-apply through a LaunchAgent. Per-keyboard remapping needs a different mechanism.
5. **Keyboard brightness and backlight timeout** rely on private CoreBrightness/IOKit paths; they are not App Store compatible and may break per release.
6. **Input sources**: TIS APIs are long-standing, but Apple's reference pages are archived. A sandboxed app reported unreliable `TISSelectInputSource`. Distribution outside the MAS avoids most sandbox issues.
7. **Printing**: lpadmin/cupsctl need root. NSPrinter is read-only (cannot add, remove, or set default). PMPrinter was not researched.
8. **Game controllers** have no public settings API; deep-link only.
9. **Trackpad gesture values** (2 vs 1 vs 0) are not documented; the mapping must be derived from the UI per macOS version.
10. **macOS 13 to 26 differences** were not checked in detail. The keys above are generally the same across versions, but Tahoe/27 changes are unverified.

## Sources

- Apple TN2450, Remapping Keys in macOS 10.12 Sierra: https://developer.apple.com/library/content/technotes/tn2450/_index.html
- IOHIDParameter.h (IOHIDFamily open source): https://opensource.apple.com/source/IOHIDFamily/IOHIDFamily-421.18.3/IOHIDSystem/IOKit/hidsystem/IOHIDParameter.h.auto.html
- Apple Cocoa-dev mailing list on mouse acceleration (2002): https://lists.apple.com/archives/cocoa-dev/2002/Mar/msg00735.html
- Apple NSPrinter docs: https://developer.apple.com/documentation/appkit/nsprinter.md
- Apple Force Touch support: https://support.apple.com/en-euro/102309
- Apple Help, Dictation (Fn twice default): https://support.apple.com/en-us/guide/mac-help/mh40769/10.15/mac/10.15
- mathiasbynens/dotfiles .macos (raw): https://raw.githubusercontent.com/mathiasbynens/dotfiles/main/.macos
- macos-defaults.com keyboard and trackpad (slugs only, pages not readable): https://macos-defaults.com/keyboard/ and https://macos-defaults.com/trackpad/
- KeyRepeat / InitialKeyRepeat (dev.classmethod): https://dev.classmethod.jp/articles/mac-keyboard-speed-2/
- InitialKeyRepeat write-up (DEV): https://dev.to/ackshaey/the-30-second-hack-that-will-speed-up-your-coding-more-than-any-framework-2men
- hidutil remap notes (rakhesh): https://rakhesh.com/mac/using-hidutil-to-map-macos-keyboard-keys/
- Register, hot-key mechanism (2009, CGS calls): https://www.theregister.co.uk/2009/02/24/hotkeys_framework2/
- nix-darwin AppleFnUsageType: https://mynixos.com/nix-darwin/option/system.defaults.hitoolbox.AppleFnUsageType
- activateSettings discussion (NixOS): https://discourse.nixos.org/t/system-activationscripts-alternative/64822
- Hexnode trackpad script: https://www.hexnode.com/mobile-device-management/help/script-to-configure-trackpad-settings-on-macos-devices.md
- Macworld tap-to-click login: https://www.macworld.com/article/187148/logintap.html
- Jamf trackpad thread: https://community.jamf.com/general-discussions-2/track-pad-behaviors-9965
- CUPS lpadmin man page (opensource.apple.com): https://opensource.apple.com/source/cups/cups-372/cups/doc/help/man-lpadmin.html
- macadminsdoc printing: https://macadminsdoc.readthedocs.io/en/latest/General/Peripherals/Printing.html
- JumpCloud add printer: https://jumpcloud.com/support/add-a-printer-on-mac-devices
- Apple developer forum, TIS functions (archived reference): https://developer.apple.com/forums/thread/124268
- Technical Q&A QA1810 (TIS sample): https://developer.apple.com/library/archive/qa/qa1810/_index.html
- Karabiner-Elements (per-device remapping background): https://karabiner-elements.pqrs.org/
