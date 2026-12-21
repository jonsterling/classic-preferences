# 00 - Architecture and mechanisms for a third-party System Settings clone

Scope: shared infrastructure only (deep links, embedding, live defaults, privileges, profiles, private APIs, prior art). Per-pane research is out of scope.

Verification legend:
- **[LOCAL]** verified by reading this Mac (macOS 27 / Darwin 27.0.0, build 26A411 per Sound.appex) with read-only commands.
- **[WEB]** from web search results (the search tool returned few primary sources for several questions; see gaps).
- **[KNOWN]** general knowledge, not re-verified in this session. Treat as a hypothesis to test.

---

## 1. Deep links and pane identifiers

### 1.1 Mechanism

- URL scheme: `x-apple.systempreferences:<ID>` where `<ID>` is either a settings-extension bundle identifier (macOS 13+ "Ventura-style") or a legacy `com.apple.preference.*` / `com.apple.preferences.*` ID (pre-13 prefPane IDs, still accepted for many panes). An anchor is appended with `?`, e.g. `com.apple.preference.security?Privacy_Camera`.
- [LOCAL] The gate for URL support is in each extension's Info.plist: `EXAppExtensionAttributes.SettingsExtensionAttributes.allowsXAppleSystemPreferencesURLScheme`. 51 of the 52 settings extensions on this Mac set it to `true`. The only exception is `com.apple.Home.PrivacySettingsExtension` (`false`), which should not be linked by URL (verified in the Section 1.3 table).
- [LOCAL] The legacy alias is `SettingsExtensionAttributes.legacyBundleIdentifier` (and `legacyPrefPaneBundleName`). Some extensions list several (e.g. Battery maps to `com.apple.preference.battery` and `com.apple.preferences.EnergySaverPrefPane`; Siri maps to speech and spotlight).
- [LOCAL] The canonical IDs also appear in System Settings' sidebar plist, `/System/Applications/System Settings.app/Contents/Resources/Sidebar124.plist` (e.g. `com.apple.settings.PrivacySecurity.extension`, `com.apple.systempreferences.AppleIDSettings:icloud`). Note the `:icloud` suffix form, which is a sub-pane.

### 1.2 Commands

```sh
# Open System Settings itself (bundle ID com.apple.systempreferences)
open -b com.apple.systempreferences

# Open a pane (CLI); quote the URL because of the '?' in the shell
/usr/bin/open "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"
/usr/bin/open "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"
```

```swift
// Swift
NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!)
```

Gotcha [WEB, community reports, not re-tested on 27]: some legacy `?Anchor` forms only resolve on the older pane model; a Keyboard Maestro thread reports several panes "no longer opening as expected" on Sequoia. Test every anchor on the target OS build. (Source: https://forum.keyboardmaestro.com/t/system-settings-lock-screen/37658)

### 1.3 Pane table (this Mac, [LOCAL])

Primary ID = `CFBundleIdentifier` of the settings extension. "Legacy" = `legacyBundleIdentifier`. "x-apple URL" = `allowsXAppleSystemPreferencesURLScheme`. The `Bundle` column is the `.appex` in `/System/Library/ExtensionKit/Extensions/`. Anchors are NOT listed because the bundles carry none in their plists; anchors below Section 1.4 are community-sourced and unverified.

| Pane (display name) | Primary URL ID (`x-apple.systempreferences:`) | Legacy ID | x-apple URL | Bundle (.appex) |
|---|---|---|---|---|
| Accessibility | `com.apple.Accessibility-Settings.extension` | `com.apple.preference.universalaccess` | yes | AccessibilitySettingsExtension |
| AirDrop & Handoff | `com.apple.AirDrop-Handoff-Settings.extension` | - | yes | AirDropHandoffExtension |
| Appearance | `com.apple.Appearance-Settings.extension` | `com.apple.preference.general` | yes | Appearance |
| Battery | `com.apple.Battery-Settings.extension` | `com.apple.preference.battery`, `com.apple.preferences.EnergySaverPrefPane` | yes | PowerPreferences |
| Bluetooth | `com.apple.BluetoothSettings` | `com.apple.preferences.Bluetooth` | yes | Bluetooth |
| CDs & DVDs | `com.apple.CD-DVD-Settings.extension` | `com.apple.preference.digihub.discs` | yes | CDs & DVDs Settings Extension |
| ClassKit | `com.apple.ClassKit-Settings.extension` | - | yes | ClassKitSettings |
| Classroom | `com.apple.Classroom-Settings.extension` | `com.apple.ClassroomSettings` | yes | ClassroomSettings |
| Control Center | `com.apple.ControlCenter-Settings.extension` | - | yes | ControlCenterSettings |
| Coverage (AppleCare-ish) | `com.apple.Coverage-Settings.extension` | - | yes | CoverageSettings |
| Date & Time | `com.apple.Date-Time-Settings.extension` | `com.apple.preference.datetime` | yes | DateAndTime Extension |
| Desktop & Dock (Desktop part) | `com.apple.Desktop-Settings.extension` | `com.apple.preference.dock` | yes | DesktopSettings |
| Displays | `com.apple.Displays-Settings.extension` | `com.apple.preference.displays` | yes | DisplaysExt |
| Family | `com.apple.Family-Settings.extension` | `com.apple.preferences.FamilySharingPrefPane` | yes | FamilySettings |
| Focus | `com.apple.Focus-Settings.extension` | - | yes | FocusSettingsExtension |
| Follow-Up | `com.apple.FollowUpSettings.FollowUpSettingsExtension` | - | yes | FollowUpSettingsExtension |
| Game Center | `com.apple.Game-Center-Settings.extension` | - | yes | GameCenterMacOSSettingsExtension |
| Game Controllers | `com.apple.Game-Controller-Settings.extension` | - | yes | GameControllerMacSettings |
| Headphones | `com.apple.HeadphoneSettings` | - | yes | HeadphoneSettingsExtension |
| Home (privacy) | `com.apple.Home.PrivacySettingsExtension` | - | **no** | HomePrivacySettingsExtension |
| Internet Accounts | `com.apple.Internet-Accounts-Settings.extension` | `com.apple.preferences.internetaccounts` | yes | InternetAccountsSettingsExtension |
| Keyboard | `com.apple.Keyboard-Settings.extension` | `com.apple.preference.keyboard` | yes | KeyboardSettings |
| Language & Region (Localization) | `com.apple.Localization-Settings.extension` | `com.apple.Localization` | yes | Localization |
| Lock Screen | `com.apple.Lock-Screen-Settings.extension` | - | yes | LockScreen |
| Login Items & Extensions | `com.apple.LoginItems-Settings.extension` | - | yes | LoginItems |
| Mouse | `com.apple.Mouse-Settings.extension` | `com.apple.preference.mouse` | yes | MouseExtension |
| Network | `com.apple.Network-Settings.extension` | `com.apple.preference.network` | yes | Network |
| VPN | `com.apple.NetworkExtensionSettingsUI.NESettingsUIExtension` | - | yes | VPN |
| Wi-Fi | `com.apple.wifi-settings-extension` | `com.apple.preference.network` | yes | Wi-Fi |
| Notifications | `com.apple.Notifications-Settings.extension` | `com.apple.preference.notifications` | yes | NotificationsSettings |
| Printers & Scanners | `com.apple.Print-Scan-Settings.extension` | `com.apple.preference.printfax` | yes | PrinterScannerSettings |
| Profiles | `com.apple.Profiles-Settings.extension` | `com.apple.preferences.configurationprofiles` | yes | ProfilesSettingsExt |
| Screen Time | `com.apple.Screen-Time-Settings.extension` | `com.apple.preference.screentime` | yes | ScreenTimePreferencesExtension |
| Lock/Security Improvements | `com.apple.SecurityImprovements-Settings.extension` | - | yes | SecurityImprovementsExtension |
| Privacy & Security | `com.apple.settings.PrivacySecurity.extension` | `com.apple.preference.security` | yes | SecurityPrivacyExtension |
| Sharing | `com.apple.Sharing-Settings.extension` | `com.apple.preferences.sharing` | yes | Sharing |
| Siri | `com.apple.Siri-Settings.extension` | `com.apple.preference.speech`, `com.apple.preference.spotlight` | yes | SiriPreferenceExtension |
| Software Update | `com.apple.Software-Update-Settings.extension` | `com.apple.preferences.softwareupdate` | yes | SoftwareUpdateSettingsExtension |
| Sound | `com.apple.Sound-Settings.extension` | `com.apple.preference.sound` | yes | Sound |
| Spotlight | `com.apple.Spotlight-Settings.extension` | `com.apple.preference.speech`, `com.apple.preference.spotlight` | yes | SpotlightPreferenceExtension |
| Startup Disk | `com.apple.Startup-Disk-Settings.extension` | `com.apple.preference.startupdisk` | yes | StartupDisk |
| About (System Profiler) | `com.apple.SystemProfiler.AboutExtension` | - | yes | AboutExtension |
| Time Machine | `com.apple.Time-Machine-Settings.extension` | `com.apple.prefs.backup` | yes | TimeMachineSettings |
| Touch ID & Password | `com.apple.Touch-ID-Settings.extension` | `com.apple.preferences.password` | yes | Touch ID & Password |
| Trackpad | `com.apple.Trackpad-Settings.extension` | `com.apple.preference.trackpad` | yes | TrackpadExtension |
| Transfer or Reset | `com.apple.Transfer-Reset-Settings.extension` | - | yes | TransferResetExtension |
| Users & Groups | `com.apple.Users-Groups-Settings.extension` | `com.apple.preferences.users` | yes | UsersGroups |
| Wallet & Apple Pay | `com.apple.WalletSettingsExtension` | - | yes | WalletSettingsExtension |
| Wallpaper | `com.apple.Wallpaper-Settings.extension` | `com.apple.preference.desktopscreeneffect` | yes | Wallpaper |
| Storage | `com.apple.settings.Storage` | - | yes | Storage |
| General (sidebar) | `com.apple.systempreferences.GeneralSettings` | - | yes | GeneralSettings |
| Apple ID | `com.apple.systempreferences.AppleIDSettings` | `com.apple.preferences.AppleIDPrefPane` | yes | AppleIDSettings |

Also present in the sidebar plist but not in the table above: `com.apple.preferences.ClassKitPreferencePane`, `com.apple.systempreferences.AppleIDSettings:icloud` (sub-pane form).

Counts: 52 settings extensions total (`EXExtensionPointIdentifier = com.apple.Settings.extension.ui`). 51 are `x-apple` URL-enabled. Only `com.apple.Home.PrivacySettingsExtension` is `false`. Several of the `-` legacy-ID rows have no prefPane counterpart, so the primary ID is the only URL form for them.

The 45 `.prefPane` stubs in `/System/Library/PreferencePanes/` exist on disk and map the legacy IDs. I did not reliably check their `NSPrefPaneAnchors` (my first `plutil` query used the wrong key and returned empty, so anchor presence is unknown). I did not verify whether these bundles still load executable code. Treat them as legacy identifiers, not as embeddable UI.

Other 'settings-intents' and appintents helper bundles in the same folder (e.g. `com.apple.settings-intents.*`, `com.apple.systempreferences.*Intents`) are App Intents extensions, not panes. Ignore them for deep links.

### 1.4 Anchors (community, unverified on macOS 27)

From the older guides (pre-Ventura), anchors take the form `?Privacy_Camera`, `?Privacy_Microphone`, `?Privacy_Accessibility`, `?FileVault`, `?Firewall` etc. Known to be used by the community on `com.apple.preference.security`. Source: https://mbsplugins.de/archive/2020-04-05/MacOS_System_Preference_Links . Ventura-era reports say `com.apple.preference.security?Privacy_Contacts` still worked in Ventura. Source: https://macscripter.net/t/-/74147 . No authoritative 27-era anchor list was found. Plan: enumerate anchors from the pane binary at runtime rather than hard-coding them.

### 1.5 Community lists

- https://github.com/jaywcjlove/SystemSettings-URLs-macOS - the most current community list found. Gives the `open` and NSWorkspace forms. Use it as a cross-check; do not treat it as authoritative.
- rmcdongit's "Apple System Preferences URL Schemes" gist (labelled for macOS 10.15, legacy IDs) and its forks by ben-xD and ehjmx. Several forks on gist.github.com. Useful for legacy anchors only. Source: https://gist.github.com/ehjmx and https://gist.github.com/ben-xD (forks; the original rmcdongit page did not appear in search).
- MacMost: https://macmost.com/?p=34261 (Sequoia 15.2 table of IDs) and https://macmost.com/?p=34285 ("Creating links directly to System Settings").

### 1.6 Finding IDs on this machine (read-only)

```sh
# Enumerate settings extensions with their legacy aliases (what I used)
cd /System/Library/ExtensionKit/Extensions
python3 -I -c 'import glob,subprocess,json
for p in glob.glob("*.appex/Contents/Info.plist"):
    d=json.loads(subprocess.run(["/usr/bin/plutil","-convert","json","-o","-",p],capture_output=True,text=True).stdout)
    a=d.get("EXAppExtensionAttributes",{}); s=a.get("SettingsExtensionAttributes")
    if s: print(d.get("CFBundleIdentifier"), s.get("legacyBundleIdentifier"), s.get("allowsXAppleSystemPreferencesURLScheme"))'
```

Note: in these plists the settings keys sit under `EXAppExtensionAttributes`, not at the top level. Nested-key lookups with `plutil -extract` returned nothing until the path was corrected.

---

## 2. Embedding Apple's settings UI

### 2.1 Legacy prefPanes (NSPreferencePane)

- [LOCAL] The stubs are still present in `/System/Library/PreferencePanes/` (45 bundles). The settings extension for Sound points back to `legacyPrefPaneBundleName = Sound.prefPane`, i.e. the bundle is kept as the legacy anchor for the ID mapping. There is no evidence the prefPane code runs as a real pane on macOS 13+.
- [WEB] Eclectic Light (2022) says third-party prefPanes "should still work" when installed in `~/Library/PreferencePanes` or `/Library/PreferencePanes`, and the sidebar is built from `.prefPane` bundles there. That article is from Ventura launch and may not reflect 27. Source: https://eclecticlight.co/2022/10/11/from-control-panels-to-system-settings-in-ventura/
- [WEB] Hexnode: the MDM `SystemPreferences` payload was deprecated in Ventura, controlled by `DisabledSystemSettings`. That is MDM, not prefPane loading. Source: https://www.hexnode.com/forums/topic/hiding-profile-pane-on-macos-devices/
- Conclusion: a host app can load a third-party `.prefPane` with `NSPreferencePane` if the bundle is 64-bit and the pane is self-contained, but this is only useful for vendor panes. It cannot load Apple's panes, which are now ExtensionKit extensions (Section 2.2). Verify on macOS 27 with a test pane before depending on it.

Snippet (legacy, untested on 27):

```swift
let bundle = Bundle(url: URL(fileURLWithPath: "/System/Library/PreferencePanes/Sound.prefPane"))!
bundle.load()
let principal = bundle.principalClass as? NSPreferencePane.Type
let pane = principal?.init(bundle: bundle)   // NSPreferencePane(bundle:)
```

Caveat [KNOWN]: Apple's own `.prefPane` files are not expected to load in a third-party process, and loading them would not give you the modern pane UI.

### 2.2 ExtensionKit settings extensions (`com.apple.Settings.extension.ui`)

- [LOCAL] System Settings is the host. `/System/Applications/System Settings.app` has these entitlements (from `codesign -d --entitlements -`):
  - `com.apple.Settings.extension.host` = true
  - `com.apple.extensionkit.host.extension-point-identifiers` = [`com.apple.Settings.extension.ui`]
  - `com.apple.developer.extension-host.systemprefsapp.appleid`, `.privacy`, `.sharing` = true
  - `com.apple.private.appintents.extension-host` and many `com.apple.private.*` entries
- [LOCAL] The extensions (e.g. `Sound.appex`) declare `EXExtensionPointIdentifier = com.apple.Settings.extension.ui`. Their `Info.plist` also carries `CloudSyncConfiguration` (storeIdentifier like `com.apple.cloudsettings.sound`) and search metadata (`searchTermsFileName`).
- [LOCAL] The `.appex` bundles' entitlements did not print with the simple `codesign` call, so I could not confirm their entitlements from this shell. Check with `codesign -d --entitlements :- <path>` on the nested binary.
- [WEB] `EXHostViewController` is public, macOS 13.0+ (docs). Its configuration takes an extension identity and scene identifier. Source: https://developer.apple.com/documentation/extensionkit/exhostviewcontroller.md . Docs do not mention Settings-extension hosting.
- [WEB] An Apple DTS thread (Quinn) says ExtensionKit on iOS requires host and extension in the same app, and that a host-to-extension entitlement he was asked about doesn't exist for iOS. Source: https://developer.apple.com/forums/thread/812973 . Not macOS, not settings.

Assessment: a third party can host ExtensionKit extensions only for extension points the third party itself declares (`com.apple.<yourapp>.<point>`), using the public `EXHostViewController` on macOS 13+. The Settings extension point is **not** public. Its host side is gated by `com.apple.Settings.extension.host` and `com.apple.extensionkit.host.extension-point-identifiers`, which are Apple-signed entitlements. A third-party app cannot grant itself those, and AMFI enforces restricted entitlements on distribution builds. Therefore, embedding Apple's `com.apple.Settings.extension.ui` appex in a third-party app is not feasible through supported means. [KNOWN, consistent with entitlement enforcement; not tested here]

Test you can run without changing settings: check whether `EXHostViewController` can be instantiated with one of the Apple `.appex` identities and whether the system refuses it. Expect a denial, which is the answer you need.

### 2.3 Practical alternatives

- Launch System Settings to the pane with the URL scheme (Section 1). This is the only supported "show Apple's UI" path.
- Re-implement each pane in your own AppKit UI and read/write the same preference keys (Section 3) and system services.

---

## 3. Applying defaults live

### 3.1 cfprefsd

- [KNOWN] `cfprefsd` (per-user, plus a system instance) caches preference values. Editing a plist directly on disk can be overwritten by the cache, or may not be seen by running processes until the cache refreshes. Write through the API, not the file:

```swift
// Preferred: writes through cfprefsd, and other processes see it
let d = UserDefaults(suiteName: "com.apple.Sound")  // suite for another domain
d?.set(true, forKey: "SomeKey")
// Or the CF API directly
CFPreferencesSetAppValue("SomeKey" as CFString, true as CFPropertyList, "com.apple.Sound" as CFString)
CFPreferencesAppSynchronize("com.apple.Sound" as CFString)
```

- [KNOWN] `CFPreferencesSynchronize(domain, user, host)` forces a sync, using `kCFPreferencesCurrentUser` and `kCFPreferencesAnyHost` for the common case. `CFPreferencesAppSynchronize` is the single-domain form.
- [KNOWN] `killall cfprefsd` works but has caveats: launchd restarts it, it can drop unsaved values in other apps, and it does not reload running apps' in-memory state. Use it only as a diagnostic. [WEB] A Stack-Overflow-style pattern is common but not authoritative for 27.
- [KNOWN] Writing another app's domain (`com.apple.*`) through the API works for many system domains, but **not** for sandboxed container domains (below).

### 3.2 Distributed notifications and live refresh

- [KNOWN] Common notifications: `AppleInterfaceThemeChangedNotification` (appearance), `com.apple.KeyboardUIModeDidChange` (keyboard mode), `com.apple.accessibility.api` (AX). Post with `DistributedNotificationCenter.default().postNotificationName(...)`. Whether a given app reacts depends on it observing that name; apply and verify per pane.
- [KNOWN] Many panes re-read on demand, so a write plus a targeted notification may be enough. Some need the owning daemon to be restarted.

### 3.3 activateSettings

- [LOCAL] `/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings` exists (290848 bytes, root-owned, mode 755). I did not run it (no state changes permitted).
- [WEB] The NixOS thread used `activateSettings -u` in an activation script to apply settings without logout. Source: https://discourse.nixos.org/t/system-activationscripts-alternative/64822 . That shows it existed on the systems they targeted; it does not show behaviour on 27.
- [KNOWN] It is a private tool. Its effect (re-reading user settings) is undocumented. Test on a test user before relying on it.

### 3.4 Restarting system UI processes

- [KNOWN] `killall Dock`, `killall SystemUIServer`, `killall ControlCenter`, `killall Finder`. launchd relaunches them. Use these only after writing the relevant domain. Avoid for general use; they flash and can lose state.

### 3.5 Container preferences and App Data protection

- [WEB] The Apple DTS thread on `kTCCServiceSystemPolicyAppData` says macOS 14 container protection blocks access to another app's container preferences, and that the "wants to access data from other apps" prompt is part of it. Source: https://developer.apple.com/forums/thread/801461 and https://developer.apple.com/forums/thread/839190 .
- [WEB] A macOS 27 beta report (from a search summary; the exact thread URL was not pinned) describes a plist write inside another app's container being blocked even with sudo, attributed to a newer security system. Single report; not confirmed. Treat as "expect blocking" on 27.
- [KNOWN] Writing `~/Library/Containers/<bundle>/Data/Library/Preferences/*.plist` from outside that app is the path TCC's App Data service protects. It requires the controlling app to hold `kTCCServiceSystemPolicyAppData` (user approval) or Full Disk Access. Prefer public domains (`com.apple.*` non-container) and avoid container writes.

---

## 4. Privileges

### 4.1 Root helper with SMAppService

- [WEB] Apple DTS (Quinn) says `SMAppService.daemon(plistName:)` can fully replace `SMJobBless` for privileged helpers. Source: https://developer.apple.com/forums/thread/725811 and https://developer.apple.com/forums/thread/795686 .
- [WEB] An agent runs as the logged-in user; a root helper needs `SMAppService.daemon`, not `.agent`. Source: https://developer.apple.com/forums/thread/795686 .
- [WEB] Pitfalls reported: entitlement `com.apple.developer.service-management.managed-by-main-app` missing on the helper blocks launch; a root daemon could not open a keyboard HID device exclusively where the SMJobBless helper could; some macOS 26 Macs had XPC failures to an SMAppService LaunchDaemon (`fullPath is nil`). Sources: https://developer.apple.com/forums/thread/843622 , https://developer.apple.com/forums/thread/813148 , https://developer.apple.com/forums/thread/795686 .
- [WEB] No official Apple sample was confirmed in these results. The older `EvenBetterAuthorizationSample` (SMJobBless era) is the reference for the XPC/auth side only. Source: https://developer.apple.com/library/mac/samplecode/EvenBetterAuthorizationSample/Listings/Read_Me_About_EvenBetterAuthorizationSample_txt.html . Check WWDC22 "Creating helper tools / SMAppService" and current sample code in the Apple developer library.

Sketch:

```swift
// Bundle: Contents/Library/LaunchDaemons/com.example.helper.plist
let svc = SMAppService.daemon(plistName: "com.example.helper.plist")
try svc.register()   // user approval in System Settings > Login Items
// Then connect: NSXPCConnection(machServiceName: "com.example.helper", options: .privileged)
```

### 4.2 Authorization

- [KNOWN] `AuthorizationExecuteWithPrivileges` has been deprecated since 10.7 and is not a supported path. It is also unavailable in new SDKs. Use an XPC helper (above) and `AuthorizationCreate` with `kAuthorizationRightExecute` only for the helper's gate, or `SMAppService` approval.
- [KNOWN] Do not shell out to `sudo` from the GUI app.

### 4.3 TCC permissions the app itself needs

| Need | TCC / permission | Notes |
|---|---|---|
| Read `TCC.db` or write `com.apple.universalaccess` (for some AX settings) | Full Disk Access | [KNOWN] |
| Drive AX (accessibility) of other apps | Accessibility | [KNOWN] |
| Automate System Events / other apps via AppleScript | Automation (per target app) | [KNOWN] |
| Write another app's container prefs | `kTCCServiceSystemPolicyAppData` | [WEB] Section 3.5 |
| Helper that changes system config | Root (SMAppService daemon), plus user approval | Section 4.1 |

### 4.4 Sandbox and App Store

- [KNOWN] The app cannot be sandboxed if it writes system domains, reads `TCC.db`, or talks to a root helper that does the same. Sandboxed apps cannot use the TCC entitlements above. Distribute outside the App Store (Developer ID, notarised). This matches the stated distribution plan.

---

## 5. Configuration profiles (mobileconfig)

- [WEB] Since macOS 11 Big Sur, `profiles install` is no longer allowed on the command line for silent installs. Removal still works. Sources: https://kb.filewave.com/books/profiles-apple/page/macos-11-big-sur-and-later-profiles-require-mdm/revisions/10603/changes , https://jumpcloud.com/blog/macos-big-sur-mdm-required .
- [WEB] A profile installed by hand must be approved by the user in System Settings (Profiles pane). Source: https://www.macitynet.it/?p=949605 (secondary).
- [WEB] Supervised and MDM-managed devices get extra controls (bootstrap tokens, removing profiles). Source: https://developer.apple.com/forums/thread/650065 .
- [WEB] The `DisabledSystemSettings` key (MDM payload) can hide or disable panes. Source: https://www.hexnode.com/forums/topic/hiding-profile-pane-on-macos-devices/ .
- Gap: no authoritative, current list of settings that are MDM-only. Use Apple's Platform Deployment docs and the profile payload reference for 27. The rule of thumb [KNOWN]: anything in a `com.apple.*` managed preference domain (`com.apple.applicationaccess`, `com.apple.SoftwareUpdate` with restrictions, FileVault, Firewall with MDM, etc.) needs MDM or a supervised profile, and a user-installed profile is needed for the ones that accept user-scope payloads. Verify each setting before promising it.

Implication for the app: a "profile-backed" setting is a different product path (MDM-style managed config). Keep it out of the first version.

---

## 6. Calling private frameworks from Swift

### 6.1 Loading private frameworks

- Private frameworks live in `/System/Library/PrivateFrameworks/`. On macOS 11+ they are in the dyld shared cache, not on disk as files (the files are stubs or absent). Load with:

```swift
let h = dlopen("/System/Library/PrivateFrameworks/Settings.framework/Settings", RTLD_NOW)
let sym = dlsym(h, "SomeSymbol")
// or
let cls = NSClassFromString("SomePrivateClass")
```

- Bridging: declare the private interface in an Objective-C header (`@interface SomePrivateClass : NSObject ... @end`) and import via the bridging header, or use `@objc` protocols. Check each method exists first (`responds(to:)`).

### 6.2 Inspecting the dyld shared cache (this Mac, [LOCAL])

- Cache files are on disk: `/private/var/db/dyld/` (and the Preboot Cryptex copy at `/System/Volumes/Preboot/Cryptexes/OS/System/Library/dyld`). Observed names: `dyld_shared_cache_arm64e`, `.01`, `.02`.
- `dyld_info` is present at `/usr/bin/dyld_info`. Use `-exports` and `-linked` on a framework extracted from the cache.
- `ipsw` and `class-dump` are NOT installed (checked with `which`). Install `ipsw` (https://github.com/blacktop/ipsw) to extract frameworks from the cache: `ipsw dyld extract`, `ipsw class-dump`.
- Read-only inspection in this session did not extract a framework, so the symbol list is not verified.

### 6.3 Hardened runtime and library validation

- [KNOWN] Hardened runtime with library validation (`com.apple.security.cs.disable-library-validation` off) means your process can only load Apple-signed libraries from the cache. Loading private frameworks via `dlopen` is generally allowed because they are Apple-signed, but a third-party build cannot inject into Apple processes.
- [KNOWN] Private entitlements (`com.apple.private.*`, `com.apple.Settings.extension.host`, `com.apple.developer.extension-host.*` as used above) cannot be granted to a third-party app. AMFI (`AppleMobileFileIntegrity`) rejects unsigned or unauthorised restricted entitlements on distribution builds. Disabling SIP / AMFI (`amfi_get_out_of_my_way=1` boot-arg) is the only dev-only route and is not shippable.

### 6.4 Pattern for the app

- Use public APIs first. Wrap every private call behind a protocol with a runtime check (`NSClassFromString`, `respondsToSelector`). Feature-gate per OS version. Have a fallback that opens the Apple pane via URL (Section 1). This keeps the app working when a private symbol moves between releases.

---

## 7. Prior art

These were found in search; no code was read in this session. Check licences before copying.

| Project | What it is | Relevance |
|---|---|---|
| https://github.com/jaywcjlove/SystemSettings-URLs-macOS | Community list of Settings pane URLs and IDs | Deep-link reference (Section 1) |
| https://github.com/david-swift/SettingsKit-macOS | Library for a SwiftUI settings window | Building block for own window |
| Sindre Sorhus "Settings" Swift package | Library for a preferences window in a macOS app | Building block, MIT |
| https://github.com/orchetect/SettingsAccess | SwiftUI settings scene access | Building block |
| https://github.com/PallavAg/MacOS-Clone-SwiftUI | SwiftUI desktop clone | Only general UI mockup, not settings |
| Hammerspoon `hs.audiodevice`, `hs.brightness` | Lua-driven control of audio devices and display brightness | Learn from API shape; https://www.hammerspoon.org/docs/ , https://github.com/Hammerspoon/hammerspoon |
| TinkerTool, Onyx, Lunar, BetterDisplay, m-cli, macprefs, SwiftBar, Raycast | Known for system-setting automation, defaults editing, display control, scripting | Not verified in this session; cite from memory only. Check each project's own repo before relying on it. |

Gap: no Swift open-source project was found that reproduces the System Settings icon grid. The "System Preferences" style grid is an original design, so the app builds its own `NSCollectionView` / `LazyVGrid`.

---

## Gaps and things I could not verify

- Anchor list for macOS 27 pane URLs (Section 1.4): not found. Enumerate at runtime from the Sidebar plist or pane binaries.
- Whether `NSPreferencePane` still runs Apple's legacy prefPanes on macOS 27: not tested.
- `EXHostViewController` hosting of Apple's Settings extension: no evidence either way on the web. Inference from entitlement enforcement; not run.
- `activateSettings -u` behaviour on 27: not run (no state changes permitted).
- MDM-only settings list: not found as a complete list.
- `ipsw` and `class-dump` are not installed here, so no symbol-level check of private frameworks was done.
- Entitlements of the `.appex` bundles could not be read from this shell with `codesign`.

## Sources

- https://github.com/jaywcjlove/SystemSettings-URLs-macOS
- https://gist.github.com/ehjmx , https://gist.github.com/ben-xD (forks of the rmcdongit gist)
- https://macmost.com/?p=34261 , https://macmost.com/?p=34285
- https://mbsplugins.de/archive/2020-04-05/MacOS_System_Preference_Links
- https://macscripter.net/t/-/74147
- https://forum.keyboardmaestro.com/t/system-settings-lock-screen/37658
- https://eclecticlight.co/2022/10/11/from-control-panels-to-system-settings-in-ventura/
- https://www.hexnode.com/forums/topic/hiding-profile-pane-on-macos-devices/
- https://developer.apple.com/documentation/extensionkit/exhostviewcontroller.md
- https://developer.apple.com/forums/thread/812973
- https://discourse.nixos.org/t/system-activationscripts-alternative/64822
- https://developer.apple.com/forums/thread/801461 , https://developer.apple.com/forums/thread/839190
- https://developer.apple.com/forums/thread/725811 , https://developer.apple.com/forums/thread/795686 , https://developer.apple.com/forums/thread/843622 , https://developer.apple.com/forums/thread/813148
- https://developer.apple.com/library/mac/samplecode/EvenBetterAuthorizationSample/Listings/Read_Me_About_EvenBetterAuthorizationSample_txt.html
- https://kb.filewave.com/books/profiles-apple/page/macos-11-big-sur-and-later-profiles-require-mdm/revisions/10603/changes
- https://jumpcloud.com/blog/macos-big-sur-mdm-required
- https://developer.apple.com/forums/thread/650065
- https://github.com/blacktop/ipsw
- https://www.hammerspoon.org/docs/ , https://github.com/Hammerspoon/hammerspoon
- https://github.com/david-swift/SettingsKit-macOS , https://github.com/orchetect/SettingsAccess
- https://github.com/PallavAg/MacOS-Clone-SwiftUI

Local evidence (read-only): `/System/Library/ExtensionKit/Extensions/*.appex/Contents/Info.plist` (52 settings extensions), `/System/Library/PreferencePanes/*.prefPane` (45 stubs), `/System/Applications/System Settings.app` entitlements and `Contents/Resources/Sidebar124.plist`, `/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings`, `/private/var/db/dyld/`.
