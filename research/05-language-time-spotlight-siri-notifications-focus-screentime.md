# Research 05: Language & Region, Date & Time, Spotlight, Siri, Notifications, Focus, Screen Time

Goal: for each setting, find the best way a third-party, non-App-Store macOS app with a privileged helper could read/write it without System Settings. Target: macOS 27 (Darwin 27), with 13–26 relevant.

**Confidence note.** Research was limited. Web results for macOS 26/27 specifics were thin, and several key facts come from general knowledge and are marked "unverified". Local read-only checks were run on this Darwin 27 machine. Nothing was written or changed.

## Local verification (read-only, this machine, Darwin 27)

- `defaults read -g AppleLanguages` returns `("en-US", "de-DE")`. Language order is stored as a plain array.
- `AppleICUForce24HourTime` and `AppleMeasurementUnits` are **not set** here (the key is absent, so the system default applies).
- `defaults read com.apple.ncprefs` works from the user session. It returns a readable dict with an `apps` array (for example `com.apple.FaceTime`, `content_visibility`). So the file is readable without special rights, but its format is undocumented.
- `~/Library/DoNotDisturb/DB` returns **"Operation not permitted"**. This matches TCC protection (Full Disk Access / app data protection). Any helper would need FDA or a TCC grant.
- `mdutil -s /` reports "Indexing enabled." Read works without root. Changing it needs root.
- `systemsetup -help` needs admin rights. Any call that changes settings (`-settimezone`, `-setusingnetworktime`, `-setnetworktimeserver`) therefore needs root.
- Frameworks present in `/System/Library/PrivateFrameworks`: `DoNotDisturb`, `DoNotDisturbKit`, `DoNotDisturbServer`, `UserNotificationsSettings`, `UserNotificationsKit`, `NotificationPreferences`, `Focus`, `FocusSettingsUI`, `FamilyControls`, `ScreenTimeCore`, `ScreenTimeSettingsServices`, `AssistantServices`, `AssistantSettingsFoundation`, `GenerativeAssistantSettings`.
- Frameworks present in `/System/Library/Frameworks`: `FamilyControls.framework`, `ManagedSettings.framework`, `ScreenTime.framework`. They exist on macOS but see the Screen Time section below.

## Rating key

- ✅ public and stable
- 🟡 works via `defaults`, a root-only CLI, or a private API. Undocumented, or needs restart/logout.
- 🔴 not feasible. Deep-link to System Settings only.

Root? means root is needed to write. Read is generally not root.

---

## 1. Language & Region

Global domain is `NSGlobalDomain`. Writes apply to new processes only. Most UI language changes need logout/login.

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Preferred languages order | (b) `defaults` | `NSGlobalDomain AppleLanguages` (array of strings, e.g. `en-US`, `de-DE`). Public read: `Locale.preferredLanguages` / `NSLocale.preferredLanguages`. | No (user) | No. Requires logout/login for the system UI. Apps pick it up on relaunch. | 🟡 |
| Region (locale) | (b) `defaults` | `NSGlobalDomain AppleLocale` (string, e.g. `en_US`). Read: `Locale.current`. | No | No. Relaunch apps, then logout. | 🟡 |
| Calendar | (b) `defaults` | `NSGlobalDomain AppleICUDateFormatStrings` and calendar keys are not fully documented (unverified). Calendar identifier is also reflected in `AppleLocale` (`@calendar=…`). | No | Relaunch apps. | 🟡 |
| Temperature unit | (b) `defaults` | `NSGlobalDomain AppleTemperatureUnit` (string `Celsius` / `Fahrenheit`). Not in search results, so unverified. | No | Relaunch apps. | 🟡 |
| Measurement system | (b) `defaults` | `NSGlobalDomain AppleMeasurementUnits` (string `Centimeters` / `Inches`) and `AppleMetricUnits` (bool). Known widely in dotfiles; not confirmed for macOS 27. | No | Relaunch apps. | 🟡 |
| First day of week | (b) `defaults` | `NSGlobalDomain AppleFirstWeekday` (dict, e.g. `{gregorian = 1;}` = Sunday). Unverified. Public read: `Calendar.current.firstWeekday`. | No | Relaunch apps. | 🟡 |
| Date / number formats | (b) `defaults` + (a) for reading | `AppleICUDateFormatStrings` dict and `AppleICUNumberFormatStrings` (unverified key names). Public read via `DateFormatter` / `Locale`. | No | Relaunch apps. | 🟡 |
| 24-hour time | (b) `defaults` | `NSGlobalDomain AppleICUForce24HourTime` (bool). Confirmed the key is not set locally. Also `AppleICUForce12HourTime` for the reverse. | No | Relaunch apps. Menu bar clock refresh needs SystemUIServer restart. | 🟡 |
| Live Text | (b) `defaults` | Undocumented key in `com.apple.SpeechRecognition` / `com.apple.VisionKit`-related domains (unverified). No public API. | No | Unknown. | 🔴 (unverified) |
| Per-app language | (b) `defaults` + (a) for own app | Each app stores its own override in its domain `AppleLanguages` (`defaults write com.example.App AppleLanguages -array de`). Public: `NSLocale` / `Bundle.preferredLocalizations` is read-only from inside the app. Writing it for another app works via `defaults` on that domain. | No | No. The target app must relaunch. | 🟡 |
| Deep link | (f) | `x-apple.systempreferences:com.apple.Localization-Settings.extension` (unverified identifier). | — | — | 🔴 |

Public API for languages: no write API. Changes to global language need `defaults` or `languagesetup`. `languagesetup` is a root-only utility that exists on older macOS (unverified on 27).

## 2. Date & Time

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Set time/date automatically (network time on/off) | (d) `systemsetup -setusingnetworktime on/off` | Also `-getusingnetworktime` (read). Config lives in `/Library/Preferences/com.apple.timed.plist` (root). Wrapped in `timed` daemon. | Yes | Yes, after `timed` picks it up. | 🟡 |
| Time server | (d) `systemsetup -setnetworktimeserver <host>` | Read with `-getnetworktimeserver`. Stored in `com.apple.timed` (root). Note: macOS 13+ may reject this with "Error: -setnetworktimeserver ..." (unverified). | Yes | Yes, after restart of `timed` (`launchctl kickstart`). | 🟡 |
| Time zone (manual) | (d) `systemsetup -settimezone <zone>` | Also writes `/etc/localtime` symlink. Read `-gettimezone`. | Yes | Yes for new processes. Menu bar updates after refresh. | 🟡 |
| Time zone automatic (location) | (b) root plist, (d) | `/Library/Preferences/com.apple.timezone.auto.plist`, key `Active` (bool). Unverified; the file is root-owned. Location Services is also required. | Yes | Depends on daemon. | 🟡 |
| Show date/time in menu bar clock options | (b) `defaults` | `com.apple.menuextra.clock`: keys include `DateFormat` (string), `ShowDayOfWeek`, `ShowDate`, `ShowAMPM`, `IsAnalog`, `FlashDateSeparators`, `ShowSeconds` (not all confirmed on 27). Apply with `killall SystemUIServer`. | No | After `killall SystemUIServer` (user session). | 🟡 |
| 24-hour time (also appears here) | see Language section | `AppleICUForce24HourTime`. | No | Relaunch. | 🟡 |
| Deep link | (f) | `x-apple.systempreferences:com.apple.Date-Time-Settings.extension` (unverified identifier). | — | — | 🔴 |

Public API: `NSTimeZone` / `TimeZone.current` for reading. No public write API for system time zone or network time. Setting `timed` config requires root and a privileged helper.

## 3. Spotlight

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Enabled result categories | (b) `defaults` | `com.apple.Spotlight` key `orderedItems` (array of dicts with `name` and `enabled` bool). Changing `enabled` hides categories from results. The Spotlight pane may not show the change (single source, 2018-era report). | No | Partially. `killall Spotlight`, or log out, may be needed. | 🟡 |
| Privacy exclusions list | (b) root plist, (d) | Stored in `/.Spotlight-V100/VolumeConfiguration.plist` (`Exclusions` array). Path differs on APFS (`/System/Volumes/Data/.Spotlight-V100/...`). Writing required SIP-off in older reports. Read works with `sudo`. On macOS 13+ the sealed system volume makes it root-only. | Yes | Requires `mdutil` or Spotlight restart. | 🟡 (write is fragile) |
| Help Apple improve search | (b) `defaults` | Unverified. Likely a key in `com.apple.assistant.support` (e.g. "Search Queries Data Sharing Status"). Not confirmed. | No | Unknown. | 🟡 (unverified) |
| Indexing on/off per volume | (d) `mdutil -i on/off <vol>`, `mdutil -E <vol>` (erase index) | `mdutil -s` is read-only and works without root (verified). Setting requires root. | Yes | Yes (indexing state changes immediately). | ✅ for the CLI, but root |
| Spotlight shortcut (Cmd+Space) | (b) `defaults` | `com.apple.symbolichotkeys` `AppleSymbolicHotKeys` key `64` (Spotlight Show Search), with `enabled` and `value` (parameters). Activate via `/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u`. Unverified on 27. | No | Yes after `activateSettings -u`. | 🟡 |
| Deep link | (f) | `x-apple.systempreferences:com.apple.Siri-Settings.extension` (Siri & Spotlight, unverified). | — | — | 🔴 |

Public API: `NSMetadataQuery` only queries. No public API to change Spotlight exclusions, categories or indexing state.

## 4. Siri & Apple Intelligence

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Enable Siri | (b) `defaults` | `com.apple.assistant.support` key `Assistant Enabled` (bool). Source: CIS benchmark guides for macOS 10.14–11. Not verified on macOS 26/27. Also `com.apple.Siri` `StatusMenuVisible`, `LockscreenEnabled`, `VoiceTriggerUserEnabled`. | No | Partly. `killall -HUP cfprefsd` and a restart of Siri/SystemUIServer. | 🟡 |
| Siri voice | (b) `defaults` | Undocumented (`com.apple.assistant.backedup` / `Voice` keys, unverified). | No | Unknown. | 🔴 (unverified) |
| Listen for "Hey Siri" | (b) `defaults` | `com.apple.Siri` `VoiceTriggerUserEnabled` (bool) per the CIS guides. Unverified on macOS 27. | No | Partly. | 🟡 |
| Keyboard shortcut for Siri | (b) `defaults` | `com.apple.symbolichotkeys` key `176` (Siri), unverified. | No | `activateSettings -u`. | 🟡 (unverified) |
| Siri language | (b) `defaults` | Derived from `AppleLanguages` and `com.apple.assistant.support` `Dictation Language` (unverified). | No | Relaunch. | 🟡 |
| Apple Intelligence on/off | (e) private `AssistantServices` / `GenerativeAssistantSettings` (unverified) | No documented defaults key. Enterprise control is via configuration profiles (`com.apple.applicationaccess`, `allowAssistant`). | Yes if profile | Unknown. | 🔴 |
| ChatGPT extension | (e) private / (f) | No public API. Likely a `GenerativeAssistant` extension. | — | — | 🔴 |
| Deep link | (f) | `x-apple.systempreferences:com.apple.Siri-Settings.extension` (unverified). | — | — | 🔴 |

Public API: `INVoiceShortcutCenter` and SiriKit intents only. None toggles Siri or Apple Intelligence.

## 5. Notifications

Per-app settings live in `~/Library/Preferences/com.apple.ncprefs.plist` (readable: verified). Format is undocumented: an `apps` array of dicts keyed by `bundle-id`, with a `flags` integer bitmask (alert style, badge, sound, lock screen, banners, grouping). Bit positions were not found in research. Reset the app's entry, then macOS re-prompts on next notification (community report).

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Show previews (global / per app) | (b) `defaults` on `com.apple.ncprefs` | `apps[].content_visibility` integer (verified key exists locally). Values not documented. | No | Restart `usernoted` / NotificationCenter. | 🟡 |
| Per-app allow notifications | (b) `defaults` on `com.apple.ncprefs` | Entry presence in `apps` + `flags` bit. Bit mapping unknown. | No | Restart `usernoted`. | 🟡 |
| Per-app alert style (None / Temporary / Persistent) | (b) `defaults`, (e) private `UserNotificationsSettings` | Bits in `flags` (unknown). MDM config profile covers the same options (`com.apple.notificationsettings`), which is the documented route. | No (`defaults`) / Yes (profile) | Restart `usernoted`. | 🟡 |
| Per-app badge | (b) `defaults` | Bit in `flags` (unknown). | No | Restart. | 🟡 |
| Per-app sound | (b) `defaults` | Bit in `flags` (unknown). | No | Restart. | 🟡 |
| Show on lock screen | (b) `defaults` | Bit in `flags` (unknown). | No | Restart. | 🟡 |
| Notification grouping | (b) `defaults` | Key in `apps[]` (unknown). | No | Restart. | 🟡 |
| Allow when display sleeping / mirroring | (b) `defaults` | Likely in `dnd` / `ncprefs` (unknown). | No | Restart. | 🟡 |
| Read the current state (safe) | (b) `plutil -convert xml1` on a copy | Read-only, verified the plist is readable. | No | — | ✅ |
| Public write API | — | `UNUserNotificationCenter` only affects the calling app's own notifications. No public API to change other apps' settings. | — | — | 🔴 public |
| Deep link | (f) | `x-apple.systempreferences:com.apple.Notifications-Settings.extension`. | — | — | 🔴 |

Hard to verify without a reverse-engineering source. Treat all bit-level writes as 🟡 with a backup and a per-version regression test. Also note `usernoted` restarts may drop pending notifications.

## 6. Focus

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Focus modes list | (e) private `DoNotDisturbKit` / `Focus.framework` (unverified symbols) or Shortcuts (`shortcuts list`) | Public read of the Focus list is not available. The Shortcuts route only exposes names through a shortcut. | No | — | 🟡 |
| Turn a Focus on/off (Do Not Disturb) | (d) `shortcuts run "<Set Focus shortcut>"` | A user-made Shortcut with the "Set Focus" action per Focus mode. Requires pre-created shortcuts. Public and supported, but the user must create them. | No | Yes. | ✅ (with pre-created shortcuts) |
| Turn a Focus on/off without shortcuts | (e) private `DoNotDisturbServer` / `DNDModeAssertionService` (unverified symbol names), or writing `~/Library/DoNotDisturb/DB/*.json` | The DB dir returns "Operation not permitted" here (TCC). Private API; undocumented, and any write is fragile across releases. | No (but TCC/FDA) | Maybe. | 🟡 (private) |
| Focus status (read) | (a) `INFocusStatusCenter` (Intents framework) | Public. Needs the Focus Status entitlement (`com.apple.developer.focus-status`) and the user's grant. Returns `isFocused`. | No | Yes. | ✅ |
| Schedules | (e) private or Shortcuts | Not exposed publicly. | — | — | 🔴 |
| Allowed people / apps | (e) private | Stored in Focus config. Not public. | — | — | 🔴 |
| Share across devices | (e) private / iCloud | Not public. | — | — | 🔴 |
| Do Not Disturb on/off (legacy) | (d) `shortcuts run` as above, or (e) | Same as above. | — | — | 🟡 |
| Deep link | (f) | `x-apple.systempreferences:com.apple.Focus-Settings.extension` (unverified). | — | — | 🔴 |

Community forum thread (developer.apple.com/forums/thread/729475, 2023) asked for a programmatic approach. It is unanswered, so there is no Apple-endorsed API.

## 7. Screen Time

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Downtime | (a) FamilyControls/ManagedSettings/DeviceActivity: **not usable on native macOS** per Apple DTS (Dec 2022): "only work on iOS and iPadOS". Mac Catalyst authorization fails under sandbox (`com.apple.FamilyControlsAgent ... Sandbox restriction`). | Frameworks are present on this Mac (verified) but are not usable for this purpose. | — | — | 🔴 |
| App limits | Same as above | DeviceActivity monitors app usage on iOS; no macOS path. | — | — | 🔴 |
| Content & privacy restrictions | (f) MDM / configuration profile only | `com.apple.applicationaccess` and the Screen Time payloads in Apple Device Management for supervised Macs. Not a self-install path. | Yes (profile) | Yes once installed. | 🟡 (profile only) |
| Communication limits | (f) | Family Sharing server-side. No local API. | — | — | 🔴 |
| Deep link | (f) | `x-apple.systempreferences:com.apple.preference.screentime` (commonly cited identifier; unverified on 27). | — | — | 🔴 |

Individual authorization (self-management) needs the `com.apple.developer.family-controls` entitlement, which Apple reviews. On macOS, Catalyst apps appear sandboxed and cannot reach the FamilyControls agent. A non-Catalyst macOS app would need Apple to confirm support, which it has not done as of the sources read.

---

## Caveats

1. **macOS 27 is unverified.** Almost all key names and identifiers above come from macOS 10.14–15 era guides. Verify each with `defaults read` on the target system and by diffing `defaults read -g` / `com.apple.ncprefs` before and after a manual change in System Settings.
2. **Plist writes vs. cfprefsd.** Writes through `defaults` go to the `cfprefsd` cache. Use `defaults` (not direct plist edits) and then `killall cfprefsd` / restart the relevant agent.
3. **TCC/FDA.** `~/Library/DoNotDisturb` returns "Operation not permitted" for this user session. A helper must be granted Full Disk Access, which is a user approval step, not silent.
4. **Root helpers.** `systemsetup`, `mdutil -i`, `/.Spotlight-V100`, and `/Library/Preferences/com.apple.timed*` all need root. A privileged helper (SMAppService daemon) is the right place for them.
5. **Sealed system volume.** Spotlight exclusion files live on the sealed/Data volume layout. Expect writes to fail or be reverted by the system.
6. **Private APIs.** `DoNotDisturbKit`, `UserNotificationsSettings`, `AssistantServices`, `ScreenTimeCore` are private. Usable for a personal tool, but a Mac App Store or notarized distribution may hit review or breakage. Gate them behind runtime symbol checks.
7. **Apple Intelligence / ChatGPT extension** have no documented control surface. Treat as deep-link only.
8. **Screen Time** is not feasible on macOS for a third-party app. Use a profile-based approach or deep-link.

## Sources

- Hexnode, Spotlight via profiles: https://www.hexnode.com/mobile-device-management/help/configure-spotlight-settings-on-macs-using-configuration-profiles.md
- Datto, default exclusions on macOS: https://continuity.datto.com/help/Content/kb/EB2/EB2-default-exclusions-mac.htm
- Jamf community, VolumeConfiguration.plist: https://community.jamf.com/t5/jamf-pro/10-14-cannot-modify-spotlight-v100-volumeconfiguration-plist/m-p/218682
- Jamf community, disabling Spotlight without SIP: https://community.jamf.com/t5/jamf-pro/disabling-spotlight-notification-center-without-sip/m-p/155581
- Apple Developer Forums, Focus programmatic (unanswered): https://developer.apple.com/forums/thread/729475
- Apple Developer Forums, ManagedSettings on Mac (2022 DTS reply, iOS/iPadOS only): https://developer.apple.com/forums/thread/721295
- Apple Developer Forums, FamilyControls on Mac Catalyst sandbox: https://developer.apple.com/forums/thread/814446
- Apple Developer Forums, notification settings programmatic: https://developer.apple.com/forums/thread/792875
- Hexnode, Mac notification settings: https://www.hexnode.com/mobile-device-management/help/mac-notifications-settings-for-apps.md
- SureMDM, notification profile: https://docs.42gears.com/suremdm/macos-jobs-and-profiles/macos-jobs-profiles-manage/profiles-for-macos/notification-profile
- Hexnode, disable Siri on macOS: https://www.hexnode.com/mobile-device-management/help/configuration-profile-to-disable-siri-on-macos-devices.md
- CIS Apple macOS benchmarks, Siri audit (via Tenable): https://www.tenable.com/audits/items/CIS_Apple_macOS_10.15_v2.0.0_L1.audit:468d59dc1bf10e7d1ea1d419895e42de
- Eclectic Light, global defaults (Mojave): https://eclecticlight.co/2019/08/15/global-defaults-in-macos-mojave/
- Eclectic Light, global defaults (Sierra/High Sierra): https://eclecticlight.co/2017/11/09/customising-it-all-global-defaults-in-macos-sierra-and-high-sierra/
- Ansible `osx_defaults` docs (example keys): https://docs.ansible.com/ansible/latest/collections/community/general/osx_defaults_module.html
- Heyfocus, Focus from terminal (Shortcuts route): https://heyfocus.com/blog/how-to-turn-on-mac-focus-mode-from-the-terminal/
- Drobinin, Screen Time / FamilyControls: https://drobinin.com/consulting/screen-time-family-controls/building-with-screen-time-and-family-controls/
- Apple docs, FamilyControls entitlement: https://developer.apple.com/documentation/familycontrols.md
