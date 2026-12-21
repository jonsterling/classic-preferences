# Sound, Bluetooth, Network and Firewall: settings without System Settings

Research for a third-party macOS app (Swift/AppKit, Developer ID, outside the Mac App Store) with a privileged helper. Target: macOS 27 (Darwin 27.0, build 26A428); macOS 13 to 26 noted where relevant.

Ratings: ✅ public and stable · 🟡 works via `defaults`, a private API or an undocumented key · 🔴 not feasible (deep-link only).

Verification limits: local checks were read-only (`networksetup -listallnetworkservices`, `-listallhardwareports`, `-help`, `socketfilterfw --getblockall/--getstealthmode/--getallowsigned`, `defaults read`, `nvram -p`, `scutil --nc list`, `osascript -e 'get volume settings'`). No setter was run. Almost all web sources are community posts from macOS 10.x to 15.x; I found no macOS 27 specific documentation, so every key marked "verify" needs a test on 27 before shipping.

Local state observed on this Mac (for reference): Firewall disabled (State=0), stealth off, block-all off, "automatically allow signed software" and "downloaded signed software" both enabled. Output volume 50, input 65, alert volume 100, output muted. `SystemAudioVolume=%80` present in NVRAM, `StartupMute` absent. Control Center on macOS 27 uses `NSStatusItem VisibleCC WiFi = 1`. `com.apple.sound.beep.*` and `com.apple.sound.uiaudio.enabled` are absent, so the defaults are in effect.

---

## Sound

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Output device selection | CoreAudio | `AudioObjectSetPropertyData` on `kAudioObjectSystemObject` with `kAudioHardwarePropertyDefaultOutputDevice` (global scope) | No | Yes | ✅ |
| Input device selection | CoreAudio | `kAudioHardwarePropertyDefaultInputDevice` | No | Yes | ✅ |
| Alert device | CoreAudio | `kAudioHardwarePropertyDefaultSystemOutputDevice` (the device used for system sounds, separate from the output device) | No | Yes | ✅ |
| Output volume | CoreAudio | `kAudioDevicePropertyVolumeScalar`, output scope, per channel (element 1, 2 or master 0). Some devices expose no volume control; fall back to AppleScript | No | Yes | ✅ |
| Output mute | CoreAudio | `kAudioDevicePropertyMute`, output scope. AppleScript: `set volume output muted true` | No | Yes | ✅ |
| Balance | CoreAudio | `kAudioDevicePropertyStereoPan`, output scope (0.0 to 1.0, 0.5 centre). Only on devices that expose it | No | Yes | ✅ |
| Input level | CoreAudio | `kAudioDevicePropertyVolumeScalar`, input scope. AppleScript: `set volume input volume N` | No | Yes | ✅ |
| Per-device sample rate | CoreAudio | `kAudioDevicePropertyNominalSampleRate` (get the list with `kAudioDevicePropertyAvailableNominalSampleRates`). Can glitch active streams | No | Yes (may interrupt audio) | ✅ |
| Alert volume | AppleScript (documented scripting addition) | `set volume alert volume N` (0 to 100). Read: `get volume settings` returned `alert volume:100` here. The legacy `GetSysBeepVolume`/`SetSysBeepVolume` (Sound Manager) are deprecated | No | Yes | ✅ |
| Alert sound choice | `defaults` | Domain `NSGlobalDomain` (`-g`), key `com.apple.sound.beep.sound`, type string (path such as `/System/Library/Sounds/Tink.aiff`). Missing locally means the default is in use. Source: [Hexnode script](https://www.hexnode.com/mobile-device-management/help/script-to-change-alert-sound-and-volume-settings-on-macos-devices.md) | No | Probably on next alert; verify. Some reports need app restart | 🟡 |
| Feedback when volume changes | `defaults` | `NSGlobalDomain`, `com.apple.sound.beep.feedback`, integer 0/1, default 1 ([nix-darwin docs](https://mynixos.com/nix-darwin/option/system.defaults.NSGlobalDomain.%22com.apple.sound.beep.feedback%22)) | No | Probably yes; verify | 🟡 |
| UI sound effects | `defaults` | `NSGlobalDomain`, `com.apple.sound.uiaudio.enabled`, integer 0/1 ([Zenn](https://zenn.dev/shinshinya/articles/f37735a2d597d1)) | No | Probably after logout or app restart; verify | 🟡 |
| Play sound on startup | NVRAM (`nvram`) | `sudo nvram StartupMute=%00` (on) / `%01` (off), or `SystemAudioVolume=%80` to silence. Delete with `nvram -d`. Guides say the value can revert to default after a while, and that the System Settings checkbox writes `StartupMute`. Locally `SystemAudioVolume=%80` is set and `StartupMute` is absent | Yes | At next boot | 🟡 |

Notes:
- Output, input, alert device, volume, mute, balance and sample rate are all public CoreAudio. The main effort is listening for device hot-plug (`kAudioHardwarePropertyDevices`) and per-device property presence checks.
- The alert and feedback keys are undocumented by Apple. Write them as `NSGlobalDomain` via `CFPreferencesSetValue` (with `kCFPreferencesAnyUser` only if you need it for all users) and `CFPreferencesAppSynchronize`, then verify on 27.

---

## Bluetooth

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Bluetooth on/off | Private IOBluetooth | `IOBluetoothPreferenceSetControllerPowerState(int)` (1 on, 0 off). Used by [blueutil](https://github.com/toy/blueutil). Read counterpart: `IOBluetoothPreferenceGetControllerPowerState`. Also reported in `/Library/Preferences/com.apple.Bluetooth.plist`, key `ControllerPowerState`, but the local plist does not contain it, so verify | No (as user) | Yes | 🟡 |
| List paired devices | IOBluetooth (public) | `[IOBluetoothDevice pairedDevices]` | No | n/a | ✅ |
| Connect / disconnect (classic) | IOBluetooth (public) | `-[IOBluetoothDevice openConnection:]` / `closeConnection`. BLE devices are not reachable this way | No | Yes | ✅ |
| Pair | IOBluetooth (public class) | `IOBluetoothDevicePair` with a delegate. Apple's header says a started pairing cannot be cancelled. Pairing needs its own UI and confirmation | No | Yes | 🟡 |
| Unpair / forget | Private IOBluetooth | Selector not verified. blueutil ships an EXPERIMENTAL `--unpair`; read its source to find the call on 27 | No | Yes | 🟡 |
| Rename device | Not located | No public or known private call identified in my search | n/a | n/a | 🔴 |
| Show Bluetooth in menu bar | `defaults` | Domain `com.apple.controlcenter`, key `NSStatusItem VisibleCC Bluetooth` (Sonoma+ naming, integer 1) or `-currentHost` key `Bluetooth` = 18 in older releases ([Hexnode](https://www.hexnode.com/mobile-device-management/help/script-to-show-bluetooth-menu-on-status-bar-of-macos-devices/), [CIS 13.0](https://www.tenable.com/audits/items/CIS_Apple_macOS_13.0_Ventura_v2.0.0_L1.audit:ed7e40ca35f80ff5b67db6c60394520d)). The Bluetooth key is absent locally, so verify the exact name on 27 | No | Needs ControlCenter restart (`killall ControlCenter`); verify | 🟡 |
| AirPods settings (noise control, ear detection, etc.) | Private only (BluetoothManager / CoreBluetoothUI) | No documented interface. Deep-link: `x-apple.systempreferences:com.apple.BluetoothSettings` (macOS 13+) | n/a | n/a | 🔴 |

Notes:
- Bluetooth needs a TCC permission in the app: `NSBluetoothAlwaysUsageDescription` in Info.plist, otherwise IOBluetooth calls fail silently or prompt once.
- The power setter is the one piece that is private. The stable public path for on/off is not available; if you must avoid private symbols, shipping blueutil as an external tool is the lower-risk option.

---

## Network

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Wi-Fi on/off | CoreWLAN (public) | `CWInterface.setPower(_:error:)`. CLI: `networksetup -setairportpower <device> on\|off` | Possibly (admin prompt on recent macOS); verify | Yes | ✅ |
| Join network | CoreWLAN (public) | `CWInterface.associate(to:password:)`. Listing SSIDs requires Location authorization (see caveats) | No (Keychain password) | Yes | ✅ |
| Known networks list | CLI (documented) | `networksetup -listpreferredwirelessnetworks <device>` | No (read) | n/a | ✅ |
| Remove known network | CLI (documented) | `networksetup -removepreferredwirelessnetwork <device> <ssid>`, `-removeallpreferredwirelessnetworks` | Yes (admin) | Yes | ✅ |
| Auto-join per network | Undocumented plist | Per-network flags live in `/Library/Preferences/com.apple.wifi.known-networks.plist` (exists locally, 205 KB). Opaque format, root write. `-addpreferredwirelessnetworkatindex` can add an entry but I found no documented auto-join flag | Yes | Probably after `airportd` restart; verify | 🟡 |
| Network priority | CLI (documented) plus plist | Priority = position in the preferred list. Set with `-addpreferredwirelessnetworkatindex <device> <ssid> <index> <security>` after a remove. Reorder needs remove plus re-add | Yes | Yes | 🟡 |
| Ask to join new networks | `defaults` (undocumented) | Probably `com.apple.airport.preferences` (exists locally), key `JoinMode` (values like `Automatic`, `Ask`, `Restricted`). Key name unverified | Yes (system domain) | Probably immediately; verify | 🟡 |
| Show Wi-Fi in menu bar | `defaults` | Domain `com.apple.controlcenter`, key `NSStatusItem VisibleCC WiFi` = 1. Confirmed as the key name on this Mac (macOS 27) | No | Needs ControlCenter restart; verify | 🟡 |
| Network services order | CLI (documented) or SystemConfiguration | `networksetup -ordernetworkservices "A" "B" ...`. API: `SCNetworkSetSetServiceOrder` (SCPreferences, public) | Yes | Yes | ✅ |
| Enable/disable service | CLI or SystemConfiguration | `networksetup -setnetworkserviceenabled <service> on\|off`. API: `SCNetworkServiceSetEnabled` | Yes | Yes | ✅ |
| IPv4 (DHCP, BOOTP, manual, off) | CLI or SystemConfiguration | `networksetup -setdhcp`, `-setbootp`, `-setmanual`, `-setv4off`. API: `SCNetworkProtocolSetConfiguration` on `kSCNetworkProtocolTypeIPv4` (SCPreferences) | Yes | Yes | ✅ |
| IPv6 (automatic, link-local, manual, off) | CLI or SystemConfiguration | `networksetup -setv6automatic`, `-setv6linklocal`, `-setv6manual <service> <ip> <prefix> <router>`, `-setv6off`. API: `kSCNetworkProtocolTypeIPv6` | Yes | Yes | ✅ |
| DNS servers | CLI or SystemConfiguration | `networksetup -setdnsservers <service> <dns...>` (`empty` to clear). API: `kSCPropNetDNSServerAddresses` on the DNS protocol | Yes | Yes | ✅ |
| Search domains | CLI or SystemConfiguration | `networksetup -setsearchdomains <service> <domain...>` (`empty` to clear). API: `kSCPropNetDNSSearchDomains` | Yes | Yes | ✅ |
| Proxies | CLI or SystemConfiguration | `networksetup -setwebproxy`, `-setsecurewebproxy`, `-setsocksfirewallproxy`, `-setautoproxyurl`, `-setproxybypassdomains`, `-setproxyautodiscovery`, plus `...state` variants. API: `kSCPropNetProxies` dictionary | Yes | Yes | ✅ |
| 802.1X | No public verb | `networksetup` has no 802.1X command. Options: a configuration profile (public MDM payload, user must install) or private EAPOL client (`/Library/Preferences/SystemConfiguration/com.apple.eapolclient` area, undocumented) | Yes | Yes | 🟡 |
| MTU / media | CLI (documented) | `networksetup -setMTU <port> <value>`, `-listValidMTURange`, `-setMTUAndMediaAutomatically`, `-setmedia` | Yes | Yes | ✅ |
| Ethernet / Thunderbolt Bridge (hardware, config) | CLI or SystemConfiguration | `networksetup -listallhardwareports` (no root). Thunderbolt Bridge is a normal service (`bridge0`) and uses the same IPv4/IPv6/enable calls | Yes for writes | Yes | ✅ |
| VPN: connect, disconnect, status (existing configs) | CLI (documented) | `scutil --nc list`, `scutil --nc start <name\|uuid>`, `scutil --nc stop`, `scutil --nc status`. Local `scutil --nc list` shows a Tailscale VPN service in Connected state | Probably not; verify | Yes | ✅ |
| VPN: create or edit configs | `NEVPNManager` (public, entitlement) | `NEVPNManager.shared().loadFromPreferences` then `saveToPreferences`. Needs the Personal VPN capability (`com.apple.developer.networking.vpn.api`). Developer ID support is not confirmed; a DTS thread reports `NEVPNErrorDomain` code 5 on Sonoma beta | No | Yes | 🟡 |
| Network locations | CLI (documented) | `networksetup -listlocations`, `-getcurrentlocation`, `-createlocation <name> populate`, `-switchtolocation`, `-deletelocation` | Yes | Yes | ✅ |
| Limit IP address tracking | Per-network, not feasible | Stored per SSID in the known-networks plist. No public or documented interface | n/a | n/a | 🔴 |
| Private Wi-Fi address | Per-network, not feasible | Same as above. Apple Help describes Off/Fixed/Rotating in the Details panel. No documented setter | n/a | n/a | 🔴 |
| Low data mode | Not located | No public or known private interface identified | n/a | n/a | 🔴 |

Notes:
- Writes to `SystemConfiguration` preferences (IP, DNS, proxies, services, locations) need admin authorization. The privileged helper is the right place for them (`SCPreferencesCreateWithAuthorization` or running as root).
- `networksetup` is itself a thin wrapper over SystemConfiguration, so using the API directly in the helper avoids spawning processes.

---

## Firewall

| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Firewall on/off | CLI (shipped, stable) | `/usr/libexec/ApplicationFirewall/socketfilterfw --setglobalstate on\|off`, read `--getglobalstate` ("Firewall is disabled. (State = 0)" here) | Yes | Yes | ✅ |
| Block all incoming | CLI (shipped, stable) | `socketfilterfw --setblockall on\|off`, read `--getblockall` (currently disabled here) | Yes | Yes | ✅ |
| Stealth mode | CLI (shipped, stable) | `socketfilterfw --setstealthmode on\|off`, read `--getstealthmode` (currently off here) | Yes | Yes | ✅ |
| Per-app rules | CLI (shipped, stable) | `--add <app>`, `--remove <app>`, `--blockapp <app>`, `--unblockapp <app>`, `--listapps`, `--getappblocked <app>` | Yes | Yes | ✅ |
| Automatically allow signed software | CLI (shipped, stable) | `--setallowsigned on\|off` (built-in signed software), `--setallowsignedapp on\|off` (downloaded signed software), read with `--getallowsigned` (both enabled here) | Yes | Yes | ✅ |

Notes:
- `socketfilterfw` has no Apple man page; its usage text is the reference (`socketfilterfw -h`). It has been stable since about 10.9. It is shipped rather than documented, so treat it as stable-in-practice rather than contractual.
- The firewall plist `/Library/Preferences/com.apple.alf.plist` does not exist on this Mac, so do not read or write it directly. Use the CLI.
- Changing firewall config needs root. Run it from the privileged helper.

---

## Caveats

1. **Location Services and SSIDs (affects Wi-Fi).** Since macOS 14, `CWInterface.ssid()` and BSSID return nil unless the calling process holds Location authorization. Daemons and LaunchAgents have been reported as still getting nil (Tahoe reports). Read SSIDs from a signed, Location-authorized app process, not the privileged helper. Request authorization with `CLLocationManager` `requestWhenInUseAuthorization`. Sequoia 15.1 reports even an authorized process got empty SSIDs. ([DTS thread 732431](https://developer.apple.com/forums/thread/732431), [769950](https://developer.apple.com/forums/thread/769950), [816619](https://developer.apple.com/forums/thread/816619))
2. **Entitlements and TCC.** Developer ID apps need no special entitlement for CoreWLAN, IOBluetooth or CoreAudio, but they need TCC consent: Bluetooth (`NSBluetoothAlwaysUsageDescription`), Location (`NSLocationWhenInUseUsageDescription`). `NEVPNManager` needs the Personal VPN capability and a matching profile. The Developer ID path is unverified.
3. **Privileged helper.** Root writes (`networksetup`, `socketfilterfw`, `nvram`, SCPreferences, the known-networks plist) belong in the helper. Authorize with `SMAppService` and an XPC connection, and validate caller identity.
4. **Private symbols.** The Bluetooth power, pairing removal and any plist key not listed by Apple can change in any macOS release. Test on each major release and gate the features behind a version check.
5. **`defaults` changes need a restart of the owning process.** Control Center items need `killall ControlCenter`. Sound and UI sound keys may need logout.
6. **Unverified on 27.** I found no macOS 27 documentation. All `defaults` keys (alert sound, feedback, UI sounds, Bluetooth menu bar, `JoinMode`) and the NVRAM startup-sound behaviour need a live check on this Mac, with the exact before and after states recorded.
7. **Deep-link identifiers (macOS 13+).** Sound: `x-apple.systempreferences:com.apple.Sound-Settings.extension`. Network: `x-apple.systempreferences:com.apple.Network-Settings.extension`. Bluetooth: `x-apple.systempreferences:com.apple.BluetoothSettings`. Firewall: no modern identifier found; legacy was `com.apple.preference.security?Firewall`. Verify on 27 ([MacScripter](https://www.macscripter.net/t/get-ids-system-settings-panes/76929), [SystemPreferences list](https://github.com/bvanpeski/SystemPreferences/blob/main/macos_preferencepanes-Ventura.md)).

## Sources

- networksetup usage: `networksetup -help` on this Mac; [ss64 networksetup](https://ss64.com/mac/networksetup.html)
- blueutil (IOBluetooth private power API, unpair experimental): https://github.com/toy/blueutil
- Chromium reference to `IOBluetoothPreferenceSetControllerPowerState`: https://chromium.googlesource.com/chromium/src.git/+/74.0.3704.0/device/bluetooth/bluetooth_adapter_mac.mm
- IOBluetoothDevicePair header (10.8 SDK): https://jenkins.heirloomcomputing.com/downloads/MacOSX10.8.sdk/System/Library/Frameworks/IOBluetooth.framework/Headers/objc/IOBluetoothDevicePair.h
- Sound alert keys: https://www.hexnode.com/mobile-device-management/help/script-to-change-alert-sound-and-volume-settings-on-macos-devices.md ; https://mynixos.com/nix-darwin/option/system.defaults.NSGlobalDomain.%22com.apple.sound.beep.feedback%22 ; https://zenn.dev/shinshinya/articles/f37735a2d597d1
- Startup chime NVRAM: https://www.cultofmac.com/?p=686749 ; https://maketecheasier.com/disable-macs-startup-sound
- Bluetooth menu bar: https://www.hexnode.com/mobile-device-management/help/script-to-show-bluetooth-menu-on-status-bar-of-macos-devices/ ; CIS 13.0 audit (URL above)
- SSID / Location: https://developer.apple.com/forums/thread/732431 ; https://developer.apple.com/forums/thread/769950 ; https://developer.apple.com/forums/thread/758734
- Known networks, Private Wi-Fi: https://kb.binalyze.com/air/features/acquisition/acquisition-profiles/macos-collections/wireless-network-connections ; https://docs.velociraptor.app/artifact_references/pages/macos.system.wifi ; https://support.apple.com/guide/mac-help/mh11935/mac
- NEVPNManager / Personal VPN: https://developer.apple.com/documentation/networkextension/personal-vpn ; https://developer.apple.com/forums/thread/736695
- Firewall CLI: `socketfilterfw -h` on this Mac; https://krypted.com/mac-security/command-line-firewall-management-in-os-x-10-10/embed (old, verify)
- Deep links: https://www.macscripter.net/t/get-ids-system-settings-panes/76929 ; https://github.com/bvanpeski/SystemPreferences/blob/main/macos_preferencepanes-Ventura.md
