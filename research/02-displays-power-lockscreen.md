# Displays, Energy/Battery, Lock Screen, Startup Disk

Target: macOS 27 (Darwin 27, build 26A428); macOS 13–26 also relevant.

## Scope and limits
- Local checks were read-only: `man pmset`, `pmset -g custom`, `pmset -g cap`, `defaults read`, `defaults -currentHost read`, `systemsetup` (needs admin), framework listing. No setters were run.
- DisplayServices, CoreBrightness, SkyLight, MonitorPanel and SidecarCore binaries live in the dyld shared cache, so their symbols were **not** verified with `nm`. Private symbol names come from secondary sources and are marked unverified where that applies.

## Local findings (verified on macOS 27.0)
- `pmset -g cap` lists `lowpowermode` and `highpowermode`. `pmset -g custom` shows a `powermode` key (value 2 on AC and battery). Neither `powermode` nor `lowpowermode` appears in `man pmset`, so their names and values are undocumented.
- `man pmset` documents: womp, powernap, autorestart, autorestartatconnect, lessbright, displaysleep, disksleep, sleep, schedule, repeat, hibernatemode, ttyskeepawake.
- `com.apple.screensaver` contains only `tokenRemovalAction`; the ByHost copy has `idleTime = 0` and `lastDelayTime = 600`. `askForPassword` and `askForPasswordDelay` are absent, so the GUI does not seem to store them in the normal domain on this build.
- `/Library/Preferences/com.apple.loginwindow` holds only AccountInfo, GuestEnabled, RecentUsers and lastUser.
- `systemsetup` requires admin. `pmset` reads work without root.

**Ratings:** ✅ 13 · 🟡 16 · 🔴 10 (39 rows)

## Displays
| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Resolution / scaled modes | Public CoreGraphics | `CGDisplayCopyAllDisplayModes` (with `kCGDisplayShowDuplicateLowResolutionModes` for HiDPI variants), `CGBeginDisplayConfiguration`, `CGConfigureDisplayWithDisplayMode`, `CGCompleteDisplayConfiguration` | No | Yes | ✅ |
| HiDPI unlock / custom scaled resolution | Undocumented | Override plist in /Library/Displays/Contents/Resources/Overrides (displayplacer and BetterDisplay do this) | Yes | Needs reconnect or relogin | 🟡 |
| Refresh rate | Public CoreGraphics | Read with `CGDisplayModeGetRefreshRate`, set with `CGConfigureDisplayWithDisplayMode`; also `displayplacer ... hz:N` | No | Yes | ✅ |
| HDR on/off (external) | No public toggle | BetterDisplay exposes `hdr=on|off` (Pro), mechanism unverified | ? | ? | 🔴 |
| Brightness (built-in) | Private | `DisplayServicesGetBrightness` / `DisplayServicesSetBrightness` (DisplayServices.framework). Alternative: `CoreDisplay_Display_SetUserBrightness` (unverified). `IODisplaySetFloatParameter` does **not** work on Apple Silicon built-in panels | No | Yes | 🟡 |
| Brightness (external, DDC) | Private IOKit I2C | IOAVService (Apple Silicon) or IOI2C (Intel) DDC/CI, as in m1ddc/ddcctl. Apple displays (Studio, XDR) use DisplayServices | No | Yes | 🟡 |
| Auto-brightness | None public | — | — | — | 🔴 |
| True Tone | Private (unverified) | `CBTrueToneClient` (CoreBrightness); `CBColorAdaptationEnabled` plist key is unreliable | No | ? | 🔴 |
| Night Shift on/off + strength | Private | `CBBlueLightClient`: `setStrength:commit:`, `setEnabled:` (unconfirmed); see nightlight CLI | No | Yes | 🟡 |
| Night Shift schedule | Private | `CBBlueLightClient` schedule (nightlight `schedule start|<s> <e>|off`) | No | Yes | 🟡 |
| Color profile | Public ColorSync | `ColorSyncDeviceSetCustomProfiles` | No | Yes | ✅ |
| Rotation | Undocumented | displayplacer `degree:0|90|180|270` (private CGS call) | No | Yes | 🟡 |
| Arrangement | Public CoreGraphics | `CGConfigureDisplayOrigin` | No | Yes | ✅ |
| Mirroring | Public CoreGraphics | `CGConfigureDisplayMirrorOfDisplay` | No | Yes | ✅ |
| Main display | Public CoreGraphics | Move the display to origin (0,0) with `CGConfigureDisplayOrigin` | No | Yes | ✅ |
| Sidecar | Private | SidecarCore.framework, undocumented | — | — | 🔴 |
| AirPlay display | None public | — | — | — | 🔴 |
| Universal Control | None public | Possibly `com.apple.universalcontrol` domain (unverified) | — | — | 🔴 |
| XDR presets / brightness upscaling | Private (BetterDisplay only) | Mechanism undocumented | — | — | 🔴 |

## Energy / Battery
| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Low Power Mode | pmset (undocumented key) | `pmset -a lowpowermode 1` / `powermode 0|1|2` (values unverified). Read: `ProcessInfo.isLowPowerModeEnabled` | Yes | Probably | 🟡 |
| Optimized battery charging | None public | — | — | — | 🔴 |
| System / disk sleep | pmset | `pmset -a|-b|-c sleep N disksleep N` | Yes | Yes | ✅ |
| Display sleep | pmset | `pmset -b|-c displaysleep N` | Yes | Yes | ✅ |
| Wake for network access | pmset | `womp 0|1` | Yes | Yes | ✅ |
| Power Nap | pmset | `powernap 0|1` | Yes | Yes | ✅ |
| Prevent sleep when display is off | Assertion only | `IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleSystemSleep)` works temporarily; persistent key not found | No | Not persistent | 🟡 |
| Start up after power failure | pmset | `autorestart 0|1` | Yes | On next power event | ✅ |
| Battery % in menu bar | defaults | `com.apple.menuextra.battery ShowPercent` (unverified on 27). Read battery: `IOPSCopyPowerSourcesInfo` | No | killall ControlCenter | 🟡 |
| Scheduled wake / startup / shutdown | pmset | `pmset repeat wakeorpoweron MTWRFSU 07:00:00`, `pmset schedule`, `pmset -g sched` | Yes | Yes | ✅ |
| Optimized video streaming on battery | None found | — | — | — | 🔴 |

## Lock Screen
| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Start screen saver when inactive | defaults (ByHost) | `defaults -currentHost write com.apple.screensaver idleTime -int <sec>` | No | After cfprefsd flush | 🟡 |
| Turn display off timers | pmset | `displaysleep` (battery / power adapter) | Yes | Yes | ✅ |
| Require password after sleep + delay | Profile keys | `com.apple.screensaver askForPassword`, `askForPasswordDelay`. Plain `defaults` writes are unreliable since High Sierra; a profile works | Profile | After profile is applied | 🟡 |
| Large clock | None found | — | — | — | 🔴 |
| Lock screen message | defaults (root) | `/Library/Preferences/com.apple.loginwindow LoginwindowText` | Yes | Next lock | 🟡 |
| Login window: list vs name and password | defaults (root) | `com.apple.loginwindow SHOWFULLNAME` | Yes | Next login window | 🟡 |
| Sleep / Restart / Shut Down buttons | defaults (root) | `com.apple.loginwindow PowerOffDisabled` | Yes | Next login window | 🟡 |
| Password hints | defaults (root) | `com.apple.loginwindow RetriesUntilHint` (0 disables) | Yes | Next login window | 🟡 |

## Startup Disk
| Setting | Mechanism | Specifics | Root? | Applies live? | Rating |
|---|---|---|---|---|---|
| Select startup disk | bless / systemsetup | `bless --mount <vol> --setBoot`, or `systemsetup -setstartupdisk`. On Apple Silicon this needs interactive admin authorization | Yes | Next boot | 🟡 |

## Caveats
1. Almost every 🟡 row depends on a private symbol or undocumented key. Re-check on macOS 26 and 27.
2. Plain `defaults` writes to the screensaver and loginwindow password keys are largely ignored on modern macOS. Enforcing them reliably needs a configuration profile, and installing one silently needs MDM.
3. nightlight's README says Night Shift cannot be configured programmatically. Treat that as a hint, not a verified fact.
4. BetterDisplay's HDR and XDR mechanisms are undocumented. Its CLI listens on port 55777 once Integration is enabled.
5. Unverified deep-link pane IDs: `com.apple.Displays-Settings.extension`, `com.apple.Battery-Settings.extension`, `com.apple.Lock-Screen-Settings.extension`.
6. pmset and the loginwindow rows need root, so they need a privileged helper (SMAppService daemon).
7. Public CoreGraphics is the best path for resolution, refresh rate, arrangement, mirroring and main display.

## Sources
- https://github.com/jakehilborn/displayplacer
- https://github.com/smudge/nightlight
- https://github.com/waydabber/BetterDisplay/wiki/Integration-features,-CLI
- https://www.sudo.is/docs/macos/man_pmset.html
- https://eclecticlight.co/2017/01/20/power-management-in-detail-using-pmset/
- https://pkg.go.dev/github.com/go-macos/brightness
- https://github.com/huberdf/FreeDisplay
- https://developer.apple.com/forums/thread/666383
- https://developer.apple.com/forums/thread/795074
- https://macscripter.net/viewtopic.php?pid=200991
- https://community.jamf.com/general-discussions-2/solved-set-true-tone-auto-brightness-and-brightness-level-display-settings-32080
- https://community.jamf.com/general-discussions-2/screensaver-and-password-policy-17117
- https://pages.nist.gov/macos_security/configuration-profiles/configuration-profile-layout
- https://support.apple.com/guide/mac-help/use-night-shift-mchl97bc676d/mac
