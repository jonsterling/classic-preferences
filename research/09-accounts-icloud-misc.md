# 09 - Apple Account, iCloud, and miscellaneous System Settings panes

Scope: Apple Account, iCloud (per-app toggles, storage), Family Sharing, Internet Accounts, Wallet and Apple Pay, Game Center, Game Mode, Widgets, Extensions, Classroom, Headphones, Apple Intelligence model management. Target: macOS 27 (Darwin 27.0, build 26A428 observed locally), with 13 to 26 also relevant.

Method and confidence: web search was used for a limited set of lookups (MobileMeAccounts, ACAccountStore restrictions, AirPods, PassKit, ubiquity token, GameKit, Optimize Mac Storage). Several results were thin or third-party. Many ratings below come from general platform knowledge and are marked "unverified" where I could not confirm them. Nothing was changed on the machine. Read-only local checks: private framework inventory (`/System/Library/PrivateFrameworks`), `brctl status` (summary only), and a `MobileMeAccounts` read (returned nothing, no account data recorded here).

Rating legend: ✅ public and stable. 🟡 works via `defaults`, a read-only CLI, or a private API, but undocumented or fragile. 🔴 not feasible; deep-link to System Settings only.

Private frameworks present locally (macOS 27), relevant to this area: `AppleAccount`, `AppleAccountUI`, `AccountsDaemon`, `AOSAccounts`, `CloudDocs`, `iCloudDriveCore`, `iCloudDriveService`, `iCloudQuota`, `iCloudSettings`, `FamilyCircle`, `FamilyControls`, `CloudFamilyRestrictions`, `InternetAccounts`, `PassKitCore`, `PassKitServices`, `PassKitMacHelper`, `GameCenterFoundation`, `GameCenterUI`, `GameControllerSettings`, `HeadphoneManager`, `HeadphoneSettingsUI`, `HeadphoneAssets`, `CloudSettings`, `SiriCloudSettings`.

---

## 1. Apple Account

| Setting | Mechanism | Specifics | Read/Write | Root? | Rating |
|---|---|---|---|---|---|
| Signed-in state (is any Apple Account signed in) | Public: `FileManager.default.ubiquityIdentityToken` (non-nil = iCloud available for the app). Do not use it as a login check for CloudKit; use `CKContainer.accountStatus` | Presence check only, no account name | Read | No | ✅ |
| Signed-in account name, email, photo | Private: `AppleAccount.framework` (`AAAccountManager`, unverified symbol names). Also `MobileMeAccounts.plist` in `~/Library/Preferences` | Plist key layout is undocumented. Forum reports suggest an `AccountID` under `Accounts`. Do not copy identifiers into logs or reports | Read | No | 🟡 |
| Change name or photo | None | Requires AppleAccountUI or Settings UI | Write | n/a | 🔴 |
| Sign in / sign out | Private AuthKit/AppleAccount (`AKAccountManager`, unverified). Not recommended: auth flows, 2FA, and risk of locking the user out | Do not automate. Deep-link only | Write | Yes | 🔴 |
| Devices list | Private (`AppleAccount`/`CloudKit` private device records). No public API | Deep-link | Read | No | 🔴 |
| Payment methods, subscriptions | None public. Private StoreKit and AppleAccount internals | Deep-link | Read/Write | No | 🔴 |
| Password and Security (2FA, recovery) | None | Never automate. Deep-link | Read/Write | No | 🔴 |
| Deep link | `x-apple.systempreferences:com.apple.systempreferences.AppleIDSettings` (name taken from the brief; unverified on macOS 27) | Opens the Apple Account pane | n/a | No | ✅ |

## 2. iCloud

| Setting | Mechanism | Specifics | Read/Write | Root? | Rating |
|---|---|---|---|---|---|
| iCloud Drive available for app | Public: `ubiquityIdentityToken`, then `url(forUbiquityContainerIdentifier:)` on a background thread (Apple QA1935) | Requires `com.apple.developer.ubiquity-container-identifiers` entitlement. Opens sandbox access to the container | Read | No | ✅ |
| iCloud Drive master toggle | `brctl status` (read-only summary of sync state). Toggle itself: `defaults` in `com.apple.bird` (unverified key names) and `CloudDocs.framework` (`BRAccount`, private) | `brctl` is a shipped CLI, not a supported API. Status output is verbose; treat it as diagnostic | Read: 🟡, Write: 🔴 | No (write also needs bird restart, unverified) | 🟡 (read) / 🔴 (write) |
| iCloud Drive per-app container access | Public: `url(forUbiquityContainerIdentifier:)` returns nil when the app's iCloud Drive access is off | Read per app only, from inside the app | Read | No | ✅ |
| Desktop & Documents folders sync | Private: iCloud Desktop/Documents is driven by `bird` and the FileProvider path on Sonoma+ (Eclectic Light). Toggle state stored in `com.apple.bird` (unverified) | Changing it triggers a migration; writing defaults directly is risky. Read via `brctl status`/`defaults read` | Read: 🟡, Write: 🔴 | No | 🟡 (read) / 🔴 (write) |
| Optimize Mac Storage (iCloud Drive) | Setting is in the iCloud Drive pane. On Sonoma+, behavior is FileProvider-based (Eclectic Light). The toggle reverts after a few seconds unless set again (reported bug) | No public API. `brctl evict` and `brctl download` act on individual files, not the toggle | Read: 🟡, Write: 🔴 | No | 🔴 (write) |
| Optimize Mac Storage (Storage section, media and attachments) | No public API. Stored in Photos/Messages/Mail preferences (unverified) | Deep-link | Read/Write | No | 🔴 |
| Photos (iCloud Photos) | PhotoKit (`PHPhotoLibrary`) does not expose the iCloud Photos toggle. `com.apple.photolibraryd` defaults are undocumented | Toggle requires Photos app or Settings | Read: 🔴, Write: 🔴 | No | 🔴 |
| Keychain (iCloud Keychain) | No public API for enable state. `SecItem` with `kSecAttrSynchronizable` is per item only | Read per item only; no account-level toggle | Read: 🔴, Write: 🔴 | No | 🔴 |
| Mail, Contacts, Calendars, Reminders, Notes, Safari per-service toggles | Per-service flags live in the account store (`ACAccount` data classes for iCloud, unverified) and in `MobileMeAccounts` (`Services` array, unverified). `ContactsAccounts`/`AOSAccounts` are private | Read via `ACAccountStore` if the account is visible to the app; write is private and fragile | Read: 🟡, Write: 🔴 | No | 🟡 (read) / 🔴 (write) |
| Find My Mac enabled | Read-only: `nvram fmm-mobileme-token-FMM` presence indicates Find My is set up. Also `FindMyCloudKit.framework` (private) | Do not write NVRAM. Output is a token, redact it. Reading may need admin rights (unverified) | Read | Possibly | 🟡 |
| iCloud Private Relay | None public. Network-level setting in `iCloudWebSupport`/`iCloudSettings` (private) | Deep-link | Read/Write | No | 🔴 |
| Hide My Email | None public. Private `iCloudWebSupport` | Deep-link | Read/Write | No | 🔴 |
| Storage usage (quota, used, plan) | Private: `iCloudQuota.framework` / `iCloudQuotaNetworking` (`iCloudQuotaUI` for display). No public API | Network call to iCloud quota endpoint. Undocumented, may change | Read | No | 🟡 |
| Storage plan upgrade | None | Deep-link | Write | No | 🔴 |
| Deep link | `x-apple.systempreferences:com.apple.systempreferences.AppleIDSettings:iCloud` (unverified suffix) | Opens iCloud section | n/a | No | 🟡 |

## 3. Family Sharing

| Setting | Mechanism | Specifics | Read/Write | Root? | Rating |
|---|---|---|---|---|---|
| Family members, roles, sharing state | Private: `FamilyCircle.framework` (`FamilyCircleUI` for UI). `CloudFamilyRestrictions.framework` for restriction state (unverified symbols) | Requires Apple Account context. Not stable | Read | No | 🟡 |
| Invite or remove family members | Private `FamilyCircle` service calls | Changes household membership: do not automate. Deep-link | Write | No | 🔴 |
| Screen Time and parental restrictions for a child | Public: `FamilyControls` framework is iOS/Mac Catalyst-focused and relies on Family Controls entitlement. On macOS, Screen Time is not exposed publicly | Deep-link | Read/Write | No | 🔴 |
| Deep link | `x-apple.systempreferences:com.apple.preferences.FamilySharing` (unverified) | n/a | n/a | No | 🟡 |

## 4. Internet Accounts

| Setting | Mechanism | Specifics | Read/Write | Root? | Rating |
|---|---|---|---|---|---|
| List accounts (Google, Exchange, CalDAV, etc.) | Public: `ACAccountStore` `accountsWithAccountType:` after `requestAccessToAccountsWithType:options:completion:` | Requires user consent prompt and Accounts-related entitlement for sandboxed apps (general knowledge; verify). Only accounts of the requested types | Read | No | ✅ |
| Remove an account | Public: `ACAccountStore removeAccount:withCompletionHandler:` | Destructive: removes credentials. Requires user action in practice | Write | No | ✅ (API) but do not expose without explicit user consent |
| Add an account (Google/Exchange/CalDAV) | Public add path is ACAccountStore `saveAccount:` (iOS-first, macOS behavior unverified). Preferred UI path is the Internet Accounts pane (OAuth flows) | Adding credentials programmatically is not recommended. Deep-link | Write | No | 🔴 |
| Per-account service toggles (Mail, Contacts, Calendars, Notes) | `ACAccount` `enabledDataClasses` (read) plus private `InternetAccounts.framework` / `IASAccountsStore` (write, unverified) | Writes through the private store are fragile and may not persist | Read: 🟡, Write: 🟡 | No | 🟡 |
| Restrictions on this pane (MDM) | Configuration profile (Restrictions payload, account modification); DisabledPreferencePanes includes Internet Accounts (DISA STIG, see Sources) | Managed Macs may refuse changes entirely | Read: ✅ (via `profiles show` or MDM), Write: n/a | Yes for profiles | ✅ |
| Deep link | `x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension` (name from brief; unverified on macOS 27) | n/a | n/a | No | ✅ |

Older versions: on macOS 10.x through 12, `ACAccountStore` existed with the same shape. Legacy `Accounts.framework` behavior for sandboxed apps is undocumented here; verify on target.

## 5. Wallet and Apple Pay

| Setting | Mechanism | Specifics | Read/Write | Root? | Rating |
|---|---|---|---|---|---|
| Passes the app itself added | Public: `PKPassLibrary.passes()` (macOS 11+, per third-party catalog; verify) | Apple DTS: `passes()` returns passes the user already added, scope unclear for other apps' passes | Read | No | ✅ |
| Payment passes (cards) in Wallet | Public `PKPassLibrary.passes(of: .payment)`. Unresolved whether it returns natively added cards to a third-party app (forum question open) | Likely limited without entitlements. Verify | Read | No | 🟡 |
| Default card | No public API. Set in Settings > Wallet & Apple Pay > Transaction Defaults > Default Card (iPhone path; macOS path unverified) | Apple DTS: no API for card brand or defaults | Read: 🔴, Write: 🔴 | No | 🔴 |
| Add a card | `PKAddPaymentPassViewController` is iOS only; on macOS, adding a card is a Wallet/Settings flow | Never automate card entry. Deep-link | Write | No | 🔴 |
| Deep link | `x-apple.systempreferences:com.apple.WalletSettings` (unverified) or open Wallet app | n/a | n/a | No | 🟡 |

## 6. Game Center

| Setting | Mechanism | Specifics | Read/Write | Root? | Rating |
|---|---|---|---|---|---|
| Signed-in state for the local player | Public: `GKLocalPlayer.local.isAuthenticated` after `authenticateHandler` | Setting `authenticateHandler` can show the Game Center sign-in alert on macOS 26 even without the capability (Apple forum, unresolved in excerpt). Treat as a UX risk | Read | No | ✅ |
| Sign in | Public: `authenticateHandler` presents GameKit's UI | Sign in only via the system UI. Do not script | Write | No | ✅ (system UI) |
| Sign out | None public | Deep-link | Write | No | 🔴 |
| Friends list | Public: `GKLocalPlayer` `loadFriends` (macOS 12+, requires friends permission) | Requires user consent | Read | No | ✅ |
| Nearby players | Public Game Center nearby API is iOS-centric (unverified on macOS) | Likely unavailable | Read | No | 🔴 |
| Game Center preferences (privacy, multiplayer, notifications) | Private `GameCenterUI`/`GameCenterUICore`/`GameCenterFoundation` (unverified) | Deep-link | Read/Write | No | 🔴 |
| Deep link | `x-apple.systempreferences:com.apple.Game-Center-Settings.extension` (unverified) | n/a | n/a | No | 🟡 |

## 7. Game Mode

| Setting | Mechanism | Specifics | Read/Write | Root? | Rating |
|---|---|---|---|---|---|
| Game Mode enabled (system) | No public API. Some `defaults` domain (`com.apple.gamepolicyd`, unverified) | Not documented; key names change by release | Read: 🟡, Write: 🔴 | No | 🔴 (write) |
| Game Mode per app | Not exposed publicly | Deep-link | Read/Write | No | 🔴 |
| Deep link | `x-apple.systempreferences:com.apple.Game-Mode-Settings.extension` (unverified) | n/a | n/a | No | 🟡 |

## 8. Widgets

| Setting | Mechanism | Specifics | Read/Write | Root? | Rating |
|---|---|---|---|---|---|
| Your own app's widgets | Public: WidgetKit (`WidgetCenter.shared.reloadAllTimelines`, `getCurrentConfigurations`) | Only your own widgets | Read/Write | No | ✅ |
| iPhone widgets on Mac, widget style | No public API. Private widget host state | Deep-link | Read/Write | No | 🔴 |
| Desktop and Notification Center widget layout | Private (`ChronoCore`/`WidgetKit` internals, unverified) | Do not script | Read/Write | No | 🔴 |
| Deep link | `x-apple.systempreferences:com.apple.Desktop-Settings.extension` (unverified) | n/a | n/a | No | 🟡 |

## 9. Extensions and Media Extensions

| Setting | Mechanism | Specifics | Read/Write | Root? | Rating |
|---|---|---|---|---|---|
| List extensions by point (e.g. Finder Sync, Share, Photo editing) | CLI: `pluginkit -m -p <point>` (read-only, widely used) | Output format not an API. Works for Mac apps | Read | No | 🟡 |
| Enable or disable an extension | CLI: `pluginkit -e use -i <bundle-id>` / `pluginkit -e ignore -i <bundle-id>` (widely used; undocumented) | Changes persistent extension state, can require re-launch of host | Write | No | 🟡 |
| Media extensions (Final Cut, Photos) | Same as above with `com.apple.*` media point IDs (unverified) | Same caveats | Read/Write | No | 🟡 |
| Deep link | `x-apple.systempreferences:com.apple.ExtensionsPreferences` (unverified) | n/a | n/a | No | 🟡 |

## 10. Classroom and ClassKit

| Setting | Mechanism | Specifics | Read/Write | Root? | Rating |
|---|---|---|---|---|---|
| ClassKit progress reporting (for apps you ship) | Public: ClassKit (`CLSDataStore`, `CLSNavigator`) | Only for apps in education contexts; requires an Apple Developer entitlement | Read/Write | No | ✅ |
| Classroom enrollment, Managed Apple Account for education | None public | Deep-link | Read/Write | No | 🔴 |

## 11. Headphones (AirPods settings pane)

| Setting | Mechanism | Specifics | Read/Write | Root? | Rating |
|---|---|---|---|---|---|
| Connected AirPods inventory and battery | Public-ish: `system_profiler SPBluetoothDataType` (read-only, shows connected devices and battery on recent macOS, verify) | Output is text, parse carefully | Read | No | 🟡 |
| Noise control mode (Noise Cancellation, Transparency, Off) | Private: `HeadphoneManager`/`HeadphoneSettingsUI` (unverified symbols). Apple's docs describe only the menu bar and Control Centre path | Writes to a private daemon. Not documented | Read: 🔴, Write: 🔴 | No | 🔴 |
| Automatic head detection | Apple documents this only in the AirPods pane UI (Apple AirPods Max guide). No public or defaults key confirmed | Deep-link | Read/Write | No | 🔴 |
| Spatial audio, personalized spatial audio, microphone selection | Private (`HeadphoneSettingsUI`, Bluetooth prefs `com.apple.Bluetooth` - unverified). Spatial audio per-app via `AVAudioSession` is iOS-only | Deep-link | Read/Write | No | 🔴 |
| Deep link | `x-apple.systempreferences:com.apple.Sound-Settings.extension` (Sound pane, then AirPods; unverified) | n/a | n/a | No | 🟡 |

## 12. Apple Intelligence model management

| Setting | Mechanism | Specifics | Read/Write | Root? | Rating |
|---|---|---|---|---|---|
| Apple Intelligence enabled, model download state | No public API for model management. Foundation Models framework (macOS 26+, public) exposes model availability to your app only (`SystemLanguageModel.availability`, verify) | Read availability in-app. No install or remove control | Read | No | ✅ (availability only) |
| Download or remove on-device model assets | Private (AI-related daemons, unverified) | Deep-link | Read/Write | No | 🔴 |
| Deep link | `x-apple.systempreferences:com.apple.Siri-Settings.extension` (Siri and Apple Intelligence; unverified) | n/a | n/a | No | 🟡 |

---

## Caveats

- No macOS 27-specific information was retrieved. Symbol names, plist keys, and `x-apple.systempreferences:` IDs marked "unverified" must be checked on the target before shipping.
- `MobileMeAccounts.plist` layout is undocumented. A read returned nothing on this machine, and forum evidence is from older releases.
- `brctl` is an internal tool. Use it for diagnostics only; do not depend on its output format.
- Eclectic Light says the Optimize Mac Storage toggle reverts after a few seconds unless set again. Treat any write as unreliable.
- Changing iCloud, Family, Apple Account, Wallet, or Internet Accounts state programmatically would affect the user's account and needs explicit user consent. Recommend deep-linking for all writes in this set.
- Managed Macs: a profile may disable Internet Accounts or account modification entirely, and writes will be refused.
- Private frameworks and `defaults` keys can break in any point release.

## Sources

- Apple, `FileManager.ubiquityIdentityToken`: https://developer.apple.com/tutorials/data/documentation/foundation/filemanager/ubiquityidentitytoken.md
- Apple, `url(forUbiquityContainerIdentifier:)`: https://developer.apple.com/tutorials/data/documentation/foundation/filemanager/url(forubiquitycontaineridentifier:).md
- Apple QA1935, checking iCloud Drive availability: https://developer.apple.com/library/archive/qa/qa1935/_index.html
- Apple Developer Forums, PKPass and PKPassLibrary: https://developer.apple.com/documentation/passkit/pkpass.md ; https://developer.apple.com/forums/thread/759720 ; https://developer.apple.com/forums/thread/838404
- Apple Developer Forums, Game Center sign-in alert on macOS 26: https://developer.apple.com/forums/thread/803848
- Apple, GameKit `GKLocalPlayer`: https://developer.apple.com/documentation/gamekit/gklocalplayer.md ; authenticating a player: https://developer.apple.com/documentation/gamekit/authenticating-a-player.md
- Eclectic Light, iCloud Drive Optimize Storage (2018): https://eclecticlight.co/2018/04/06/inside-icloud-drive-optimize-storage-and-its-bugs/
- Eclectic Light, iCloud Drive in Sonoma (2024): https://eclecticlight.co/2024/03/11/icloud-drive-in-sonoma-optimise-mac-storage-or-not/
- Jamf Pro Community, MobileMeAccounts.plist usage: https://community.jamf.com/t5/jamf-pro/who-is-using-icloud-command/td-p/36435 ; https://community.jamf.com/t5/jamf-pro/icloud-account-info-from-extension-attribute/m-p/333078
- Apple Discussions, MobileMeAccounts troubleshooting (user-reported, not supported): https://discussions.apple.com/thread/8577383?page=1
- DISA STIG, Internet Accounts disabled via profile (macOS 10.10 / 13 entries): https://stigviewer.com/stig/apple_os_x_10.10_yosemite_workstation/2017-04-06/finding/V-59735 ; https://stigviewer.com/stig/apple_macos_13_ventura/2024-02-06/finding/V-257203
- Hexnode, configuration profile to disallow account modification: https://www.hexnode.com/mobile-device-management/help/configuration-profile-to-disallow-account-modification-on-macos-devices.md
- Apple Support, AirPods Max settings (head detection): https://support.apple.com/en-gb/guide/airpods/dev3e3e8821d/web
- Apple Support, Mac Help, AirPods and noise control: https://support.apple.com/en-gb/guide/mac-help/mchld2f124d1/13/mac
- Tabby support, default card path on iPhone (third-party): https://support.tabby.ai/l/en/tabby-card/how-do-i-set-my-tabby-card-as-the-default-card-in-apple-wallet
