# 06 - Privacy & Security, Touch ID & Password, Users & Groups, Login Items & Extensions, Profiles

Scope: how a third-party, non-App-Store macOS app (optionally with a privileged helper) can read or change the settings of these System Settings panes. Target is macOS 27 (Darwin 27); macOS 13-26 noted where it matters.

Ratings: ✅ public and stable (documented API or documented CLI); 🟡 works via `defaults`, an undocumented key/CLI, or a private path, or is fragile; 🔴 not feasible without System Settings (deep-link only, or blocked by SIP/entitlements).

"Root?" means the operation needs uid 0 (a helper or `sudo`). Unless noted, a helper is assumed for root operations.

**Verification status.** Local read-only checks were run: `spctl --status`, `fdesetup status`, `dscl . -list /Users`, `systemextensionsctl list`, `profiles -h`. Web sources were thin for macOS 26/27. Items marked *unverified* come from general knowledge and must be tested on the target OS. Nothing that changes system state was run.

**Local observations on this machine (macOS 27.0, build 26A428):**
- `spctl --status` reports assessments enabled.
- `fdesetup status` reports FileVault On.
- `systemextensionsctl list` shows 4 system extensions: 1 Network Extension (Tailscale, Little Snitch), 1 Camera Extension (Emyn), and 1 Driver Extension (VFIOUserPCIDriver). The tool itself points to "System Settings > General > Login Items & Extensions > Network Extensions" (and Camera / Driver Extensions). That is the current pane path.

---

## 1. Privacy & Security: Location Services

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Location Services global on/off (read) | `defaults read /var/db/locationd/Library/Preferences/ByHost/com.apple.locationd` | Undocumented location of the locationd prefs. Needs root to read reliably. | Yes | n/a | 🟡 |
| Location Services global on/off (write) | `defaults write` to the same domain, then restart `locationd` | Undocumented, fragile, and can desync the UI. | Yes | Probably after `locationd` restart | 🟡 |
| Per-app location authorization (read) | `/var/db/locationd/clients.plist` | Root-only. Format is undocumented and has changed between releases. | Yes | n/a | 🟡 |
| Per-app location authorization (write) | None public. Private `CLLocationManager` setter exists but needs entitlements. | Not safe to ship. | Yes | n/a | 🔴 |
| Own app's authorization status | `CLLocationManager.authorizationStatus` / `requestWhenInUseAuthorization` (CoreLocation) | Own app only. | No | Immediately on user response | ✅ |
| Other apps' location (read via API) | None. | | | | 🔴 |
| System Services location (Setup Assistant, Find My, etc.) | System Settings only. | | | | 🔴 |

## 2. Privacy & Security: TCC categories

General facts for all TCC rows:
- `tccutil reset <Service> [bundleID]` is the only supported command. It resets to "not decided"; it cannot grant. Applies on next launch of the app.
- The TCC database is at `~/Library/Application Support/com.apple.TCC/TCC.db` (per user) and `/Library/Application Support/com.apple.TCC/TCC.db` (system). Reading it with `sqlite3` requires Full Disk Access for the reader. Writing it is blocked by SIP and by the `com.apple.private.tcc.manager` entitlement, so it is not feasible (🔴).
- Private `TCCAccessSetForBundle` needs `com.apple.private.tcc.manager`. Not feasible.
- Configuration-profile TCC payload (`com.apple.TCC.configuration-profile-policy`, "Privacy Preferences Policy Control") is the only supported way to grant access to other apps. It is an MDM feature. Whether user-approved profiles on an unmanaged Mac honor it is *unverified*, so treat it as MDM-only (🔴 for a non-MDM app).

| Category (TCC service) | Own-app query / request | Other apps: read / set | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Contacts (`AddressBook`) | `CNContactStore.authorizationStatus(for:)` / `requestAccess` | 🔴 / 🔴 | No | Yes for own app | ✅ own, 🔴 others |
| Calendars (`Calendar`) | `EKEventStore.authorizationStatus(for:)` / `requestFullAccessToEvents` | 🔴 / 🔴 | No | Yes | ✅ own, 🔴 others |
| Reminders (`Reminders`) | `EKEventStore.authorizationStatus(for: .reminder)` | 🔴 / 🔴 | No | Yes | ✅ own, 🔴 others |
| Photos (`Photos` / `PhotoLibrary`) | `PHPhotoLibrary.authorizationStatus(for:)` / `requestAuthorization(for:)` | 🔴 / 🔴 | No | Yes | ✅ own, 🔴 others |
| Bluetooth (`BluetoothAlways`) | `CBManager.authorization` | 🔴 / 🔴 | No | Yes | ✅ own, 🔴 others |
| Microphone (`Microphone`) | `AVCaptureDevice.authorizationStatus(for: .audio)` | 🔴 / 🔴 | No | Yes | ✅ own, 🔴 others |
| Camera (`Camera`) | `AVCaptureDevice.authorizationStatus(for: .video)` | 🔴 / 🔴 | No | Yes | ✅ own, 🔴 others |
| Screen & System Audio Recording (`ScreenCapture`) | `CGPreflightScreenCaptureAccess()` / `CGRequestScreenCaptureAccess()` | 🔴 / 🔴 | No | Requires app restart on many releases (*unverified for 27*) | ✅ own, 🔴 others |
| Accessibility (`Accessibility`) | `AXIsProcessTrustedWithOptions` (prompt option) | 🔴 / 🔴 | No | Usually live | ✅ own, 🔴 others |
| Input Monitoring (`ListenEvent`) | `IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)` / `IOHIDRequestAccess` | 🔴 / 🔴 | No | Usually restart needed | ✅ own, 🔴 others |
| Full Disk Access (`SystemPolicyAllFiles`) | No API. Heuristic: attempt to read a known protected file. | Cannot be set. Only the user can grant. | n/a | n/a | 🔴 |
| Files & Folders (`SystemPolicyDesktopFolder`, `...DocumentsFolder`, `...DownloadsFolder`, `...RemovableVolumes`, `...NetworkVolumes`) | No query API. The first access triggers the prompt. | Read via `TCC.db` only with FDA. | No | Yes | 🟡 |
| Automation / Apple Events (`AppleEvents`) | `AEDeterminePermissionToAutomateTarget` (prompts for a target app) | Set for other apps: 🔴 | No | Yes | ✅ own, 🔴 others |
| App Management (`SystemPolicyAppBundles`) | No public API. | 🔴 | n/a | n/a | 🔴 |
| Developer Tools (`DeveloperTool`) | `DevToolsSecurity -status` (documented in man page). `DevToolsSecurity -enable` / `-disable` needs admin auth. | Changing it from a helper needs an admin session. | Yes | Yes | 🟡 |
| Local Network (`SystemPolicyLocalNetwork`) | No query API. First `NWBrowser` / multicast access prompts. | Read via TCC.db only with FDA. | No | Restart may be needed | 🟡 |
| Media & Apple Music (`MediaLibrary` / MusicKit) | MusicKit `SKCloudServiceController.authorizationStatus` (*availability on macOS unverified*) | 🔴 | No | Yes | 🟡 |
| HomeKit (`HomeKit`) | `HMHomeManager` authorization status | 🔴 | No | Yes | ✅ own, 🔴 others |
| Passkeys access for apps and websites | `ASAuthorizationController` (own app's relying party). No public read/set for others. | 🔴 | n/a | n/a | 🔴 |
| `tccutil reset` (per service or per bundle) | `tccutil reset <Service> [bundleID]` (`man tccutil`) | Only resets. Cannot grant. | No* | Next launch | ✅ |
| Read TCC.db (others' states) | `sqlite3` on TCC.db | Needs FDA for the reader. Schema is undocumented and varies by release. | FDA | n/a | 🟡 |
| Write TCC.db | Blocked by SIP and entitlement. | | | | 🔴 |

*`tccutil reset` runs as the user for the user TCC.db; the system DB needs root.

## 3. Privacy & Security: Analytics, Ads, Gatekeeper, FileVault, other

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Share Mac analytics with Apple (read) | `defaults read /Library/Application\ Support/CrashReporter/DiagnosticMessagesHistory.plist AutoSubmit` | Key is undocumented. | No | n/a | 🟡 |
| Share Mac analytics with Apple (write) | Same plist, `defaults write` | Undocumented. Some releases recreate it. | Yes | Probably next report cycle | 🟡 |
| Share iCloud Analytics (per user) | `defaults read/write com.apple.SubmitDiagInfo AutoSubmit` (user domain) | Undocumented. | No | Maybe after restart | 🟡 |
| Personalized ads (Apple Advertising) | `defaults read/write com.apple.AdLib allowApplePersonalizedAdvertising` (user domain) | Undocumented key. Ad-tracking limit is also in `com.apple.AdLib` (`forceLimitAdTracking`). | No | Mostly live | 🟡 |
| Gatekeeper: read status | `spctl --status` | Documented man page. Returns "assessments enabled" (this machine). | No | n/a | ✅ |
| Gatekeeper: enable assessment | `spctl --global-enable` | Still exists (DISA STIG remediation). | Yes | Immediately | 🟡 |
| Gatekeeper: disable assessment | `spctl --master-disable` | On macOS 15+ it prints a message that the change must be confirmed in System Settings. Treat as not usable headless. | Yes | n/a | 🔴 |
| Gatekeeper: "Allow apps from" (App Store / identified developers) | `spctl --master-enable` (enable direction); "App Store and identified developers" is the default | Sequoia-era UI removed the "Anywhere" option. The "Anywhere" choice cannot be restored from CLI. | Yes | Immediately | 🟡 |
| Gatekeeper: "Open Anyway" for one app | Remove the quarantine attribute: `xattr -dr com.apple.quarantine <app>` | Works on the file, not a settings change. Not the same as Apple's approval (no Gatekeeper exception record). Also an unsigned-app bypass; warn users. | No (on own files) | Immediately | 🟡 |
| FileVault: read status | `fdesetup status` (documented in Apple's deployment guide) | Read-only. Works without root. | No | n/a | ✅ |
| FileVault: enable | `fdesetup enable` with user credentials (stdin / `-inputplist`) | Requires a valid enabled user and password. Enablement is asynchronous. Requires root. Handing over credentials to a helper is a security decision. | Yes | Starts encryption in background | 🟡 |
| FileVault: disable | `fdesetup disable` | Requires root and credentials. | Yes | Background decryption | 🟡 |
| FileVault: recovery key (personal / institutional) | `fdesetup changerecovery -personal` / `-institutional` (root) | Personal key is printed once to the caller; the helper must capture it. | Yes | Immediately | 🟡 |
| Lockdown Mode on/off | No documented CLI or key. | Usually requires a reboot. | n/a | n/a | 🔴 |
| Advanced Data Protection on/off | No public API. Needs iCloud account and user confirmation. | | | | 🔴 |
| Accessories need approval to connect (USB restricted) | `defaults` for the restricted-accessories setting is undocumented. | Affects USB accessory approval. | Yes | Unverified | 🟡 |
| Security: "Require admin password for system-wide changes" (read) | `security authorizationdb read system.preferences` | Documented `security` verb. Read works without root. | No | n/a | ✅ |
| Security: same setting (write) | `security authorizationdb write system.preferences` (edit the rule) | Changing authorization rules is undocumented and dangerous; a bad edit can lock out admin. | Yes | Immediately | 🟡 |
| Extensions/system extensions: list | `systemextensionsctl list` (this machine) | Documented; no root needed. Tells you the exact pane path. | No | n/a | ✅ |
| Extensions/system extensions: approve or enable | No CLI. User approval in System Settings only (for Network, Camera, Driver, Endpoint Security). | | | | 🔴 |
| Extensions/system extensions: uninstall | Owning app's deactivation request (`OSSystemExtensionRequest`) | Only the app that installed the extension. | No | Immediately | ✅ own, 🔴 others |
| Developer mode for system extensions | `systemextensionsctl developer on/off` | Undocumented in release notes. | Yes | Next load | 🟡 |

## 4. Touch ID & Password

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| List enrolled fingerprints | `bioutil -c` (count) / `bioutil -r` (read config) | `bioutil` is undocumented beyond the man page. Enrollment names are not exposed. | No | n/a | 🟡 |
| Enroll or delete fingerprints | System Settings only. | | | | 🔴 |
| Use Touch ID for unlock / Apple Pay / password autofill | `bioutil` writes (undocumented); the per-feature toggles have no public key. | | Yes | Unverified | 🔴 |
| Biometric prompt for own app's secrets | `LocalAuthentication` (`LAContext.evaluatePolicy`) | Own app only. Not a settings toggle. | No | Immediately | ✅ |
| Change login password (self) | `OpenDirectory` `ODRecord.changePassword(old, new:)` | Requires the old password. Public API. | No | Immediately | ✅ |
| Change login password (other user, admin) | `sysadminctl -resetPasswordFor <user> -newPassword ...` or `dscl . -passwd /Users/<name>` | Passwords go into process args unless done via stdin. Keychain may need re-keying (use `sysadminctl -resetPasswordFor -oldPassword`). | Yes | Immediately | ✅ (CLI documented) |
| Password autofill / Passwords app settings | None. Passwords is a separate app since macOS 15. | Own AutoFill extension via `ASCredentialProviderExtension` only. | | | 🔴 |

## 5. Users & Groups

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| List users | `dscl . -list /Users` (documented); `ODQuery` (OpenDirectory) | Filter `UniqueID >= 500` for real users. Hidden system users appear too. | No | n/a | ✅ |
| Create user | `sysadminctl -addUser <short> -fullName ... -password -` | Documented in `man sysadminctl`. Use stdin for the password. | Yes | Immediately | ✅ |
| Delete user | `sysadminctl -deleteUser <short>` (`-secure` option) | Destructive. Confirm before calling. | Yes | Immediately | ✅ (but destructive) |
| Admin flag (grant / revoke) | `dseditgroup -o edit -a <user> -t user admin` / `-d` | Documented. Must keep at least one admin. | Yes | Immediately | ✅ |
| Groups (create, add/remove members) | `dseditgroup` / `dscl` | Documented. | Yes | Immediately | ✅ |
| Guest account on/off | `defaults write /Library/Preferences/com.apple.loginwindow GuestEnabled -bool true/false` | Undocumented key, but widely used. Profile alternative is `com.apple.MCX` `DisableGuestAccount`. | Yes | Next login window display | 🟡 |
| Automatic login (set user) | `defaults write /Library/Preferences/com.apple.loginwindow autoLoginUser <short>` + `/etc/kcpassword` (XOR-obfuscated, not encryption) | Fragile (reports of "works only after first login"). Auto-login is blocked when FileVault is on. Storing kcpassword is a security weakness. | Yes | Next boot | 🟡 |
| Automatic login (off) | Delete `autoLoginUser` key and `/etc/kcpassword` | Same as above. | Yes | Next boot | 🟡 |
| Login window: show name/password, hide users | `defaults write /Library/Preferences/com.apple.loginwindow SHOWFULLNAME`, `com.apple.loginwindow` keys (e.g. `HideAdminUsers`) | Undocumented keys. | Yes | Next login window | 🟡 |
| User picture | `dscl . -create /Users/<u> Picture` / `JPEGPhoto` (OpenDirectory); `ODRecord` for the own account | `dscl` is documented, but the attribute choice varies. | Yes (other users) | Next login window / menu | 🟡 |
| Fast User Switching menu bar item | `defaults write /Library/Preferences/.GlobalPreferences MultipleSessionEnabled -bool true/false` | Undocumented. Needs logout or menu bar refresh. | Yes | After menu bar refresh | 🟡 |
| Own account settings (e.g. full name, picture for self) | `ODRecord` on the current user | Some fields are restricted without admin. | No | Immediately | 🟡 |

## 6. Login Items & Extensions

Key fact: since macOS 13 login items and background items are managed by Background Task Management (BTM) and `SMAppService`. Each app's entries are shown in System Settings > General > Login Items & Extensions.

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Own app: register as login item | `SMAppService.mainApp.register()` / `.unregister()` / `.status` (ServiceManagement, macOS 13+) | Requires app bundle. User can still disable in System Settings. | No | Yes (status updates) | ✅ |
| Own helper: register launch agent / daemon | `SMAppService.agent(plistName:)` / `.daemon(plistName:)` | Daemon registration asks for approval. | No (for agent), Yes for daemon install | Yes | ✅ |
| List login items (legacy, others) | AppleScript: `tell application "System Events" to get the name of every login item` | Legacy API; shows only some entries on macOS 13+. Needs Automation permission for System Events. | No | n/a | 🟡 |
| Add/remove another app's login item | AppleScript `make login item` / `delete login item` on System Events | Legacy and fragile. Does not create a BTM entry; it may not show in the new pane. | No | Next login | 🟡 |
| List background items (all apps, BTM) | `sudo sfltool dumpbtm` | Undocumented; output format changes between releases. Shows disposition (enabled/notified). | Yes | n/a | 🟡 |
| Enable / disable one background item | No CLI. System Settings toggle only (confirmed in an Eclectic Light article). | | | | 🔴 |
| Reset all third-party BTM state | `sudo sfltool resetbtm`, then restart | Removes all third-party login/background items and resets to defaults. Nuclear. | Yes | After restart | 🟡 |
| Auto-approve managed items (MDM) | Managed Login Items payload (`com.apple.servicemanagement` rules): match by bundle ID, team ID, or launchd label | MDM-only. Can allow, not deny (per Apple's guide). Mentions macOS 26 behavior for bundle-ID matches. | MDM | On next install | ✅ (MDM) / 🔴 (non-MDM) |
| Quick Look extensions (list) | `pluginkit -m -v -p com.apple.quicklook.preview` (documented `pluginkit`) | Read-only; no root. | No | n/a | ✅ |
| Quick Look extensions (enable / disable) | `pluginkit -e use -i <bundleID>` / `-e ignore` | Election state is per user and undocumented beyond man page. Needs `qlmanage -r` to apply. | No | After `qlmanage -r` | 🟡 |
| Share menu extensions (list, toggle) | `pluginkit -m -p com.apple.share-services` / `pluginkit -e use/ignore` | Same as Quick Look. | No | After relaunching the sharing host app | 🟡 |
| Finder extensions (list, toggle) | `pluginkit -m -p com.apple.FinderSync` / `pluginkit -e use/ignore` | Same as above. Finder restart may be needed (`killall Finder`). | No | After Finder restart | 🟡 |
| Actions / other extensions (list, toggle) | `pluginkit -m` / `pluginkit -e use/ignore` | | | | 🟡 |
| File providers (own) | `NSFileProviderManager` / `NSFileProviderDomain` | Own domains only. | No | Yes | ✅ own, 🔴 others |
| Extensions in the pane (approve, enable) | No CLI; user approval only. | Network, Camera, Driver extensions, see section 3. | | | 🔴 |

## 7. Profiles & Device Management

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| List installed profiles | `profiles -P` (or `profiles list`); `profiles show -type configuration` | Documented in the `profiles -h` output (this machine). | No (usually) | n/a | ✅ |
| Device enrolled in MDM? | `profiles status -type enrollment` | Documented. | No | n/a | ✅ |
| Install a configuration profile (unattended) | `profiles -I -F <file>` is still in the help text on this machine, but since Big Sur install needs user approval in System Settings. | Behavior on macOS 27 unverified. Treat as not feasible for unmanaged Macs. | Yes | Requires user approval | 🔴 |
| Install a configuration profile (guided) | `open <file>.mobileconfig` (opens System Settings "Profile Downloaded" prompt) | User still clicks Install. | No | After user approval | 🟡 |
| Remove a configuration profile | `sudo profiles remove -identifier <id>` (or `-type configuration`) | Works for user-installed profiles; MDM-installed profiles need the MDM server. | Yes | Immediately | 🟡 |
| Remove all profiles | `profiles -D` (help text) | Destructive. | Yes | Immediately | 🟡 |

## 8. Other items in scope

| Setting | Mechanism | Rating |
|---|---|---|
| Passwords app settings | Separate app; no settings API. | 🔴 |
| Privacy & Security pane deep link | `x-apple.systempreferences:` (see section 9) | 🟡 (anchors unverified on 27) |

---

## 9. Deep-link anchors (x-apple.systempreferences)

Status key: **V** = verified in a source; **U** = recalled from general knowledge, unverified; test each on macOS 27 before shipping.

Pane IDs:
- macOS 10.x-12: `com.apple.preference.security` (V, forum and blog sources)
- macOS 13+ (System Settings): `com.apple.settings.PrivacySecurity.extension` (U; the form with `.extension` is the Ventura+ pattern)
- Example verified in a source: `x-apple.systempreferences:com.apple.preference.security?Privacy_Automation` (V)

Privacy anchors (use the `Privacy_*` suffix after `?`). All **U** except where noted:

| Category | Anchor (suffix) |
|---|---|
| Automation | `Privacy_Automation` (V) |
| Accessibility | `Privacy_Accessibility` (U) |
| Screen & System Audio Recording | `Privacy_ScreenCapture` (U) |
| Input Monitoring | `Privacy_ListenEvent` (U) |
| Full Disk Access | `Privacy_AllFiles` (U) |
| Files & Folders | `Privacy_FilesAndFolders` (U) |
| Camera | `Privacy_Camera` (U) |
| Microphone | `Privacy_Microphone` (U) |
| Contacts | `Privacy_Contacts` (U) |
| Calendars | `Privacy_Calendars` (U) |
| Reminders | `Privacy_Reminders` (U) |
| Photos | `Privacy_Photos` (U) |
| Bluetooth | `Privacy_Bluetooth` (U) |
| Local Network | `Privacy_LocalNetwork` (U) |
| App Management | `Privacy_AppBundles` (U) |
| Developer Tools | `Privacy_DeveloperTools` (U) |
| Media & Apple Music | `Privacy_Media` (U) |
| HomeKit | `Privacy_HomeKit` (U) |
| Location Services | `Privacy_LocationServices` (U) |
| Analytics & Improvements | `Privacy_Analytics` (U) |
| Apple Advertising | `Privacy_Advertising` (U) |

Other panes (U, probably `.extension` form on macOS 13+):
- Login Items & Extensions: `com.apple.LoginItems-Settings.extension`
- Users & Groups: `com.apple.Users-Groups-Settings.extension`
- Touch ID & Password: `com.apple.Touch-ID-Settings.extension`
- Profiles: `com.apple.Profiles-Settings.extension` (U, pane may only be reachable through General)
- FileVault: reachable via `com.apple.settings.PrivacySecurity.extension?FileVault` (U)
- Lockdown Mode: `com.apple.settings.PrivacySecurity.extension?Lockdown` (U)

Test script to run on the target (not executed here): `open "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Camera"`. Log which anchors land correctly.

---

## 10. Caveats

- Sources were thin for macOS 26/27. Most macOS 27 behavior above is inferred from macOS 13-15 documentation and general knowledge. Retest each row.
- `sfltool` commands are undocumented. Apple's deployment guide and Eclectic Light confirm them, but their output format and reset scope may change.
- kcpassword is obfuscation, not encryption. Anyone with root can recover the password.
- Gatekeeper "Open Anyway" via `xattr` bypasses the check for that file. Expose it only with clear user warnings.
- The helper needs root for most write operations. Any helper that accepts passwords or FileVault credentials must follow secure handling (no argv, use stdin or `-inputplist`).
- System extensions, FileVault recovery keys and Lockdown Mode should stay deep-link only unless a specific supported path is confirmed on the target OS.

## 11. Sources

- Apple Platform Deployment guide, sfltool and BTM: https://support.apple.com/guide/deployment/depdca572563/web (fetched)
- Apple Platform Deployment guide, Privacy Preferences Policy Control payload (index only, content not retrieved): https://support.apple.com/guide/deployment/privacy-preferences-policy-control-payload-depc0aadd3c8/web (404 for a sub-link; index only)
- Eclectic Light, "Manage login and background items" (Dec 2025): https://eclecticlight.co/2025/12/03/manage-login-and-background-items/ (fetched)
- Objective-See, TCC background: https://objective-see.org/blog/blog_0x4C.html (search result)
- Spektion, TCC consent article: https://spektion.com/articles/tampering-with-macos-tcc (search result)
- HackTricks, macOS TCC: https://book.hacktricks.xyz/macos-hardening/macos-security-and-privilege-escalation/macos-security-protections/macos-tcc (search result)
- Elastic, TCC database modification rule: https://www.elastic.co/guide/en/security/current/potential-privacy-control-bypass-via-tccdb-modification.html (search result)
- Apple Community thread on `spctl --master-disable` behavior on macOS 15: https://discussions-kr-prz.apple.com/thread/255759797 (search result)
- DISA STIG for macOS 15, `spctl --global-enable` remediation: https://www.stigviewer.com/stigs/apple_macos_15_sequoia/2025-05-05/finding/V-268511 (search result)
- Xojo forum and blog on `x-apple.systempreferences` links: https://forum.xojo.com/t/tip-launch-system-preferences-via-url/53105 and https://www.mbsplugins.de/archive/2020-04-05/MacOS_System_Preference_Links/monkeybreadsoftware_blog_xojo (search result, pre-Ventura anchors)
- Jamf Community, guest account and auto-login threads: https://community.jamf.com/t5/jamf-pro/auto-login-local-user/td-p/55492 (search result, mixed reliability)
- Hexnode, guest-user script: https://www.hexnode.com/mobile-device-management/help/script-to-enable-guest-user-on-mac.md (search result)
- CIS Apple macOS benchmark, guest account (via Tenable): https://tenable.com/audits/items/CIS_Apple_macOS_10.15_v2.1.0_L1.audit:d66805bad7336a96e7c7ed6df5cf8f73 (search result)

Not retrieved (404 or not fetched): the rmcdongit "macOS System Preferences URL schemes" gist returned 404 at the URL tried. The anchor list in section 9 is therefore mostly unverified.
