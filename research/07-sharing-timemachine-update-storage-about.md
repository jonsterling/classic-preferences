# 07 - Sharing, Time Machine, Software Update, Storage, Transfer/Reset, CDs & DVDs, About

Goal: for each setting in these System Settings panes, pick the best mechanism a third-party, non-App-Store macOS app with a privileged helper could use, without System Settings. Target: macOS 27 (Darwin 27); macOS 13-26 also considered.

Rating key: ✅ public and stable. 🟡 works via defaults, CLI, or private API, but undocumented or fragile. 🔴 not feasible, deep-link only.

Verification status: Local read-only checks done (`scutil --get`, `sharing -l`, `tmutil destinationinfo`, `softwareupdate --help`, `defaults read com.apple.SoftwareUpdate`, `systemsetup -getremotelogin` (needs admin), framework listing). Most mechanisms below come from man pages mirrors, admin wikis, and forum posts. Anything not checked on macOS 27 is marked "unverified".

## Sharing

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Computer name | (a) `SCPreferencesSetComputerName` / (d) `scutil --set ComputerName` | Writes the SystemConfiguration preferences. Also `HostName` and `LocalHostName` via scutil. Read with `SCDynamicStoreCopyComputerName` (public). | Yes (privileged SCPreferences auth) | Yes for reads; Bonjour name may lag briefly | ✅ |
| Local hostname (Bonjour) | (d) `scutil --set LocalHostName` | Value must be valid DNS label (letters, digits, hyphens). Same store as above. | Yes | Yes (mDNS re-advertises) | ✅ |
| File Sharing (SMB) on/off | (d) `launchctl enable/bootstrap system /System/Library/LaunchDaemons/com.apple.smbd.plist`; also `sharing -s` for SMB share points (old man page) | Modern SMB runs as `smbd`. Whether `sharing` still works on 27 is unverified. Turning SMB off also needs `launchctl disable`. | Yes | Partly (bootstrap/bootout applies at once) | 🟡 |
| Shared folders (add/remove) | (d) `sharing -a <path>` / `sharing -r <name>` / `sharing -l` | `sharing -l` on this machine lists a share point "Benedikt Terhechte's Public Folder" with `smb` shared=1, guest access=1. Option names are from the sharing(8) man page. | Yes for add/remove | Yes | 🟡 |
| Per-user SMB access | (b) `dscl`/OpenDirectory + SMB share ACL. Stored in the `sharing` share-point record. | Undocumented. Access for each user is set in the GUI "Options" dialog. | Yes | Probably yes | 🟡 |
| Screen Sharing on/off | (d) `launchctl enable/bootstrap system com.apple.screensharing`; (c) ARD via `kickstart` (see Remote Management) | Enabling the Screen Sharing service with launchctl gives observe-only access on 10.14+, per Apple/Scripting OS X notes. Full access needs MDM or the Sharing pane. | Yes | Yes | 🟡 |
| Remote Management (ARD) on/off and privileges | (d) `/System/Library/CoreServices/RemoteManagement/ARDAgent.app/Contents/Resources/kickstart -activate [-configure -access -on -users <u> -privs -all]` | Apple's guide: kickstart gives view-only Screen Sharing on 10.14+. Since 12.1, kickstart cannot enable Screen Sharing; MDM is the supported route. Full privilege setup is best through MDM (`com.apple.ManagedClient.preferences` / Remote Management payload). | Yes | Yes for the agent | 🟡 |
| Remote Login (SSH) on/off | (d) `systemsetup -setremotelogin on|off`; `systemsetup -getremotelogin` (no root needed for read) | Since Catalina/Ventura the calling process (Terminal, the helper's parent) needs Full Disk Access, otherwise "requires Full Disk Access privileges". Alternative: `launchctl enable/bootstrap system com.openssh.sshd`. Ventura added "Allow full disk access for remote users" under General > Sharing > (i). | Yes; FDA for parent | Yes | 🟡 |
| Remote Login allowed users | (d) `systemsetup -setallowremotelogin`? / `dseditgroup -o edit -a <user> -t user com.apple.access_ssh` | `com.apple.access_ssh` group controls which users may log in via SSH. Modifying group is public CLI behavior, but Apple does not document it as a supported interface. | Yes | Yes | 🟡 |
| Remote Apple Events | (d) `systemsetup -setremoteappleevents on|off` | Same FDA rule as Remote Login. Group `com.apple.access_remote_ae` controls users. | Yes; FDA for parent | Yes | 🟡 |
| Internet Sharing | (b) `/Library/Preferences/SystemConfiguration/com.apple.nat.plist` (`NAT` > `Enabled`) + `launchctl kickstart -k system/com.apple.InternetSharing` | Undocumented. Editing the plist requires root and a restart of the NAT service. Apple's Internet Sharing UI also reconfigures `bootpd`. | Yes | Usually after kickstart | 🟡 |
| Bluetooth Sharing | (b) `defaults write com.apple.Bluetooth PrefKeyServicesEnabled` (per host) | Undocumented; the key name varies by macOS version. The UI toggle is more reliable. | No (currentHost) | Probably after bluetoothd restart | 🟡 |
| Printer Sharing | (d) `cupsctl --share-printers` / `--no-share-printers` | CUPS option. Documented in CUPS man page. Also `lpadmin -o printer-is-shared`. | Yes | Yes | ✅ |
| Media Sharing (Music/TV) | (b) `defaults` on `com.apple.amp.mediasharingd` / `home-sharing` keys | Undocumented. Home sharing needs an Apple Account sign-in, which the helper cannot automate. | No | Unknown | 🟡 |
| Content Caching on/off | (d) `AssetCacheManagerUtil activate | deactivate` (root), `isActivated`, `canActivate`, `status`, `settings`, `reloadSettings` | Public, documented in Apple's Deployment guide. `-j` gives JSON. Advanced settings need the `settings` subcommand. | Yes for activate/deactivate; no for status | Activate: yes; some settings need `reloadSettings` or service restart | ✅ |
| AirPlay Receiver on/off | (b) `defaults -currentHost write com.apple.controlcenter AirplayRecieverEnabled -bool true` (note the misspelling "Recieve") | Undocumented; the key name has been spelled this way across versions. Controlcenter may need restarting. Password is a separate key (unverified). | No | Possibly after controlcenter restart | 🟡 |
| AirPlay Receiver password | (b) `defaults` on controlcenter / AirPlay domain (unverified key) | Key name not confirmed. The UI password is stored in the keychain and the UI is the reliable path. | No | Unknown | 🟡 |
| AirDrop visibility (Off / Contacts / Everyone) | (b) `defaults write com.apple.sharingd DiscoverableMode "Off" | "Contacts Only" | "Everyone"` | Community and MDM vendors use it (Jamf, Hexnode). Apple's supported method for managed Macs is the `com.apple.NetworkBrowser` payload `DisableAirDrop`. The "Everyone for 10 minutes" mode is not confirmed as a defaults value. Plist reportedly absent on some Mojave installs. | No (or -currentHost) | Probably needs sharingd restart (`killall sharingd`) | 🟡 |
| Handoff on/off | (b) `defaults write com.apple.coreservices.useractivityd ActivityAdvertisingAllowed` / `ActivityReceivingAllowed` (currentHost) | Only the UI route is documented. Key names not confirmed on macOS 27. | No | Probably after useractivityd restart | 🟡 |
| Universal Control on/off | (b) `defaults write com.apple.universalcontrol Disable -bool true` | Undocumented. Some users report it needs logout to apply. | No | Probably after logout | 🟡 |

## Time Machine

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| List destinations | (d) `tmutil destinationinfo` | Local check: returns "ShimaTimeMachine" (Local, ID 437043B5-...). | No | n/a | ✅ |
| Add destination | (d) `tmutil setdestination -a <mount_point>` | Man page: `-a` adds to the list instead of replacing. | Yes | Yes | ✅ |
| Remove destination | (d) `tmutil removedestination <ID>` | Destination ID from `destinationinfo`. | Yes | Yes | ✅ |
| Automatic backups on/off | (d) `tmutil enable` / `tmutil disable` | Man page: both require root. | Yes | Yes | ✅ |
| Backup frequency | (🔴) | No public setting for interval. Time Machine schedules hourly/daily by itself. | n/a | n/a | 🔴 |
| Back up on battery | (b) `com.apple.TimeMachine` plist (unverified key) | Setting is in the UI, not confirmed as a defaults key. | Yes | Unknown | 🟡 |
| Exclusions (add / remove) | (d) `tmutil addexclusion -p <path>` / `tmutil removeexclusion -p <path>`; `-p` for path-based (sticky) exclusions | Man page: `addexclusion` has the same effect as the Options list. Modern versions use xattr `com.apple.metadata:com_apple_backup_excludeItem`. Excluding a path the helper cannot read needs FDA. | Yes for system paths; no for owned user paths (unverified) | Yes | ✅ |
| Encrypt backups | (🔴) for toggling on an existing destination; (d) encryption set on `tmutil setdestination` with an encrypted volume | Encryption is a property of the backup disk/volume; the "Encrypt Backups" checkbox is not exposed by tmutil. | Yes | No | 🔴 |
| Start backup | (d) `tmutil startbackup [--auto] [--block] [--destination <ID>]` | Man page: needs no root in user context, but backing up protected paths needs FDA for the caller. | Depends | Yes | ✅ |
| Stop backup | (d) `tmutil stopbackup` | Man page. | Yes | Yes | ✅ |
| Status (running, progress, phase) | (d) `tmutil status` (plist output) / `tmutil latestbackup` | `latestbackup` reportedly fails with FDA error in exported apps. | No for status; FDA for latestbackup | n/a | 🟡 |

## Software Update

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Check now / list updates | (d) `softwareupdate -l` (add `--no-scan` to avoid rescanning) | Local check: `softwareupdate --help` documents `-l`, `-d`, `-i`, `-a`, `-r`, `--os-only`, `--list-full-installers`, `--fetch-full-installer`, `--background`. | No for list (scan may need root in some versions) | n/a | ✅ |
| Install updates | (d) `softwareupdate -i <label>` / `-i -a` / `-R` / `--stdinpass --user` (Apple silicon) | Needs root, and on Apple silicon an owner account password. Passing the password over stdin works. | Yes (plus owner auth on Apple silicon) | Yes (reboot may be required) | ✅ |
| Download only | (d) `softwareupdate -d <label>` | Local check: documented. | Yes | n/a | ✅ |
| Automatic: check | (d) `softwareupdate --schedule on|off` | Forum sources say this is the master switch and keeps sub-settings. The `AutomaticCheckEnabled` key in `/Library/Preferences/com.apple.SoftwareUpdate` maps to "Automatically check". | Yes | Yes | ✅ |
| Automatic: download | (b) `defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticDownload -bool …` | Local check: key exists (value 1). Admin wiki maps it to "Download newly available updates in the background". | Yes | Next scan | 🟡 |
| Automatic: install macOS updates | (b) `defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticallyInstallMacOSUpdates -bool …` | Local check: key exists (value 0). Forum reports it worked on Mojave, not Catalina; later said fixed (unverified on 27). Apple's managed route is declarative Software Update config on supervised Macs (macOS 15+). | Yes | Next scan | 🟡 |
| Automatic: install app updates | (b) `com.apple.commerce` `AutoUpdate` (+ `AutoUpdateRestartRequired`) | Admin wiki mapping. Forcing "true" reportedly did not work in 2017; re-test. | Yes | Next scan | 🟡 |
| Automatic: security responses and system files | (b) `CriticalUpdateInstall` and `ConfigDataInstall` in `com.apple.SoftwareUpdate` | Local check: both keys exist (value 1). Admin wiki maps them to "Install security updates" and "Install system data files". | Yes | Next scan | 🟡 |
| Beta updates enrollment | (e) `/System/Library/PrivateFrameworks/Seeding.framework/Resources/seedutil` (`enroll`, `unenroll`, `list`, `current`) | Local check: `seedutil` present (213.6K). Private tool, may need root, verbs unverified on 27. Also `com.apple.SoftwareUpdate` `Enable` reset key (unverified). | Yes | Next scan | 🟡 |
| Recommended-only installs | (d) `softwareupdate -i -r` | Documented in local `--help`. | Yes | n/a | ✅ |

## Storage

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Total / available space | (a) `URL.resourceValues` with `.volumeAvailableCapacityForImportantUsageKey`, `.volumeTotalCapacityKey` (also `NSURLVolumeAvailableCapacityForImportantUsageKey`) | Public and stable since 10.13. Includes purgeable space. | No | n/a | ✅ |
| Usage per category (Apps, Documents, System Data, Photos, etc.) | (🟡) `du`, `diskutil apfs list`, and private APIs (StorageKit/ `com.apple.storagekit`) | No public API for the Storage pane's category numbers. `du` is slow and misses purgeable/System Data. Private framework path not confirmed. | No | n/a | 🟡 |
| Recommendations: Empty Trash automatically, Optimize Storage, Store in iCloud | (f) Deep link only. Behaviour is in `com.apple.storagemgmtd` / UI, with some defaults under `com.apple.bird` (unverified). | Settings keys not confirmed. Deep link: `x-apple.systempreferences:com.apple.settings.Storage` (unverified on 27). | n/a | n/a | 🔴 |
| Empty Trash automatically on/off | (b) `defaults write com.apple.finder FXRemoveOldTrashItems -bool true` | Finder key for auto-empty after 30 days. Not the same as the Storage pane toggle, which may use another key (unverified). | No | Finder restart | 🟡 |
| Optimize Storage (purge) | (d) `tmutil thinlocalsnapshots <mount> <bytes> 4` (thins local snapshots); `purge` | Thinning local snapshots is documented in tmutil man. Full "Optimize" also deletes iCloud-offloaded files, which has no public API. | Yes for thinning | Yes | 🟡 |

## Transfer or Reset (Erase All Content and Settings)

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Erase All Content and Settings | (f) Deep link only. Runs the Erase Assistant from System Settings. | Destructive. Not a public or CLI action. Do not automate. Erase Assistant has no documented CLI. | n/a | n/a | 🔴 |
| Transfer (Migration Assistant) | (d) `/System/Library/CoreServices/Migration Assistant.app` (GUI only); `systemmigrationd` internal | Not scriptable publicly. | n/a | n/a | 🔴 |

## CDs & DVDs

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Action on media insert (Music, Pictures, Ignore, Ask, etc.) | (b) `defaults write com.apple.digihub com.apple.digihub.<cd|dvd|blank>.<music|picture|video|...>.appeared -dict action -int <n> ...` | Key names come from DiscoveryKit era, undocumented. Action integers and "open app" value need verifying on 27. Use `defaults -currentHost` if the key is per host. | No | Probably needs digihub restart | 🟡 |
| Optical media support toggle | (f) No public key found | Apple removed external optical from most UIs. | n/a | n/a | 🔴 |

## About

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Model name / identifier | (a) `sysctlbyname("hw.model")`; IOKit `IOPlatformExpertDevice` `model` | Public. Display name (e.g., "MacBook Pro") needs a lookup table or `system_profiler`. | No | n/a | ✅ |
| Chip / CPU | (a) `sysctlbyname("machdep.cpu.brand_string")`; `hw.optional.arm64` | Public. | No | n/a | ✅ |
| Memory | (a) `sysctlbyname("hw.memsize")`; `ProcessInfo.processInfo.physicalMemory` | Public. | No | n/a | ✅ |
| Serial number | (a) IOKit `IOPlatformSerialNumber` via `IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))` | Public IOKit property. Do not log or transmit it in the shipped app. | No | n/a | ✅ |
| macOS version | (a) `ProcessInfo.processInfo.operatingSystemVersion` / `NSProcessInfo` | Public. | No | n/a | ✅ |
| Coverage / AppleCare status | (🔴) Not public. Apple's coverage check (`checkcoverage.apple.com`) is a web service. | Do not scrape with the serial number without consent. | n/a | n/a | 🔴 |
| Displays | (a) `NSScreen` / `CGDisplay*` APIs | Public. | No | n/a | ✅ |
| Storage summary | (a) see Storage section | Public volume capacity keys. | No | n/a | ✅ |
| System Report | (d) `system_profiler SPHardwareDataType` (and other SP data types) | Documented CLI. Omit `-detailLevel full` if you do not want the serial in the output. | No | n/a | ✅ |
| Open System Report | (f) Deep link (`x-apple.systempreferences:` pane for About; System Report app `/System/Applications/Utilities/System Information.app`) | Launch the app directly via `NSWorkspace`. | n/a | n/a | ✅ |

## Caveats

- Several "CLI" mechanisms in this list (sharing(8), tmutil details, softwareupdate scheduling) were verified against man-page mirrors and admin wikis, not Apple's current man pages on macOS 27. Run `man` on the target before shipping.
- Full Disk Access is the most common blocker. Grant FDA to the process that spawns `systemsetup`, `tmutil latestbackup`, and scripts that touch protected paths. A privileged helper's own FDA grant is separate from the parent app's grant. Apple's own "Allow full disk access for remote users" option (Ventura+) can replace FDA for sshd.
- Anything that writes `/Library/Preferences/...` or `launchctl` system domains needs root through the helper. Do not run these from user context.
- `defaults` writes in `com.apple.sharingd`, `com.apple.controlcenter`, `com.apple.coreservices.useractivityd`, `com.apple.digihub`, and `com.apple.SoftwareUpdate` are undocumented. Expect breakage across releases. Gate each on a version check and read back the value after writing.
- Several settings apply only after a daemon restart (`sharingd`, `controlcenter`, `useractivityd`, `digihub`, `softwareupdated`). Pick the least disruptive restart per setting.
- Managed Macs: prefer MDM payloads where available (Software Update declarative config, NetworkBrowser `DisableAirDrop`, Remote Management payload, PrivacyPreferencesPolicyControl for FDA). They survive OS updates.
- Destructive or account-bound actions (Erase, Transfer, Apple Account sign-in for Media Sharing, coverage lookups) stay deep-link only.

## Sources

- sharing(8) and tmutil(8) man pages mirror: https://www.unix.com/man-page/osx/8/tmutil/
- tmutil man page discussion (Eclectic Light): https://eclecticlight.co/2020/01/22/time-machine-11-tmutil/
- Apple Developer Forums, tmutil latestbackup FDA: https://developer.apple.com/forums/thread/784254
- Apple support, systemsetup FDA note (archived, Catalina era): https://support.apple.com/en-us/HT210595
- Scripting OS X, Screen Sharing and Mojave (kickstart/launchctl notes): https://scriptingosx.com/2018/09/apple-remote-desktop-screen-sharing-and-mojave/
- Apple Remote Desktop guide, Enable remote management: https://support.apple.com/guide/remote-desktop/apd8b1c65bd/mac
- Allowing a Remote Computer to Access Your Mac (Ventura FDA option): https://mjtsai.com/blog/2023/04/28/allowing-a-remote-computer-to-access-your-mac/
- Apple Platform Deployment guide (Content Caching, AssetCacheManagerUtil): https://support.apple.com/guide/deployment/depc8f669b20/web
- AssetCacheManagerUtil(8) mirror: https://unix.com/man-page/mojave/8/assetcachemanagerutil/
- Jamf community, sharingd DiscoverableMode: https://community.jamf.com/t5/jamf-pro/airdrop/m-p/280370
- Hexnode, AirDrop discoverability profile: https://www.hexnode.com/mobile-device-management/help/configuration-profile-to-set-up-airdrop-discoverability-settings-on-mac
- Apple support, change AirDrop and Handoff settings: https://support.apple.com/guide/mac-help/mchl6a407f99/mac
- Jamf community, software update automation (Catalina): https://community.jamf.com/t5/jamf-pro/enable-automatic-software-updates-in-macos-catalina/m-p/147716/highlight/true
- macadmins wiki, macOS updates keys: https://macadminsdoc.readthedocs.io/en/latest/Profiles-and-Settings/OS-X-Updates.html
- Relution docs, system updates setting: https://hub.relution.io/en/docs/apple-macos/policies/system-updates-setting/
- Local checks on this machine (read-only): `scutil --get ComputerName`, `sharing -l`, `tmutil destinationinfo`, `softwareupdate --help`, `defaults read /Library/Preferences/com.apple.SoftwareUpdate`, framework and seedutil listing under `/System/Library/PrivateFrameworks`.
