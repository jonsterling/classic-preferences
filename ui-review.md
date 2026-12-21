# System Preferences Classic: visual QA review

Window tested: main window, 668 x 569 to 668 x 533 pt (sizes changed as panes loaded). All 29 panes were opened. Every tab, sidebar category and listed sheet was opened. Sheets were closed with Cancel, or Done where no Cancel exists, and no values were edited.

Severity: high = broken or unusable, medium = clearly wrong-looking, low = cosmetic or minor.

## Reported issue: Network > Advanced... sheet, "D..." tab bar

Not reproduced. In Network > Wi-Fi, USB 10/100/1G/2.5G LAN, Tailscale and Thunderbolt Bridge, the sheet's tab bar shows two full-width segments, "TCP/IP" and "DNS", centered above the panel. There is no "D..." truncation. The "mostly empty box" part does match: the IPv4 fields sit in the middle of a large empty panel (see the first Network item below).

I could not change the window width to try a narrower layout. A corner drag had no effect, and a click on the green zoom button showed no visible change. If you still see the collapsed tab, it is likely tied to window width or a different window size.

## Network

- **[medium] Advanced... sheet, all services: only two tabs.** Wi-Fi, USB and Thunderbolt sheets show only "TCP/IP" and "DNS". macOS normally also offers WINS, 802.1X, Proxies and Hardware for these services, so the tab set looks incomplete. Verify against the intended feature list.
- **[medium] Service list contains display entries.** The list includes "LG Monitor Controls 5", "LG Monitor Controls 4", "LG Monitor Controls 3", "LG Monitor Controls 2" and "LG Monitor Controls", each with a monitor icon and "Not Connected". These are not network services and look like display entries mixed into the service enumeration.
- **[low] Advanced... sheet, TCP/IP tab: content floats in a large empty panel.** The Configure IPv4 row and address fields sit in the centre of a panel roughly 440 x 250 pt, with no other content.

## Security & Privacy

- **[low] Firewall tab: status shows "Checking..." for several seconds.** The status reads "Checking..." for about 6 to 14 seconds before it changes to "Firewall: Off". The two buttons stay greyed out during that time.
- **[low] Firewall tab: Firewall Options... is disabled while the firewall is off.** The sheet could not be opened without turning the firewall on, which I did not do. Not reached (see Couldn't reach).
- **[low] Privacy tab: sidebar may be missing categories.** The list has 14 categories, from Location Services to Bluetooth. Files and Folders and Media & Apple Music are not present. This may be intentional, so I have not confirmed it as a defect.

## Mission Control

- **[low] Hot Corners... sheet has only "Done", no "Cancel".** Use Done only when nothing was edited. The layout itself is fine.

## Language & Region

- **[medium] Footer contains internal QA wording.** "Only Region is confirmed on macOS 27; the other keys are not set on this Mac and unverified." This reads as a developer note and should not appear in the UI.

## Spotlight

- **[medium] Search Results tab: tab bar overlaps the content panel.** The tab strip sits over the top border of the content box, so the first banner is cramped against the tab strip. The inner box's bottom edge also does not line up with the outer frame. Zoom in to see both.
- **[medium] Search Results banner contains internal jargon.** "(the old com.apple.Spotlight orderedItems list is not present on this Mac)."
- **[low] Privacy tab: empty list with no empty-state message.** The Search Privacy list is blank below its heading.

## Notifications

- **[medium] App names garbled in Application notifications.** Examples: "comle.Passbook.bundle" with the ID com.apple.Passbook; "comle.PlatformSSO.notifications.bundle"; "comle.reminders.bundle"; "comle.ReplayKitNotifications.bundle". The name appears to be built from the bundle ID with a bad prefix transform. These rows also show a generic cube icon instead of an app icon.
- **[low] Banner exposes implementation detail.** "Notification styles are stored as an undocumented bitmask that macOS can overwrite at any time..."

## Displays

- **[low] Night Shift tab: ambiguous manual-mode state.** "Manual: Turn On Until Tomorrow" is checked while the Schedule popup reads "Off".
- **Note (not counted):** The first AXPress on the Night Shift tab reported success but did not switch tabs. A second press worked. This may be a tool quirk rather than an app bug.

## Dock & Menu Bar

- **[low] Magnification slider appears enabled while its checkbox is off.** The slider looks active although Magnification is unchecked.

## Energy Saver

- **[medium] "Never" value label appears twice.** Under the "Turn display off after" slider, the right end reads "Never", and a second "Never" wraps to a new line under "1 min" on the left. The duplicate label looks broken.
- **[medium] Schedule... sheet shows raw system identifiers.** "[0] wake at 10/19/2026 09:30:00 by 'com.apple.alarm.user-invisible-com.apple.calaccessd.alarmEngine.alarm.name'". Internal alarm IDs should be presented as readable event names.
- **Note (not counted):** The Schedule sheet's "Cancel Repeating Events" button is destructive. I did not click it.

## Keyboard

- **[low] Text tab: checkboxes sit flush against the panel's left edge.** The checkbox column starts about 3 pt inside the panel border, with no visible padding. The same pattern appears in several panes; see the cross-pane note at the end.
- **Shortcuts tab (all 6 categories):** fine.

## Desktop & Screen Saver

- **[medium] Screen Saver tab footer contains developer notes.** "The module is stored in the per-host com.apple.screensaver preferences. Modern screen savers are system extensions, so macOS may ignore a choice made here; verify with Preview."
- **[low] Toolbar title truncated.** The toolbar reads "Desktop & Screen S..." at this window width.

## Trackpad

- **[low] Scroll & Zoom and More Gestures: footer text sits on the panel's bottom border.** "Some trackpad changes take effect after you log out and back in." is jammed against the bottom edge with no padding. The checkboxes on More Gestures also sit flush against the left edge.

## Sound

- **[low] "Select an alert sound:" and "Select a device..." labels sit flush against the panel's left edge.** Same cross-pane padding issue.

## Printers & Scanners

- **[low] Long load.** A spinner shows for about 8 seconds before the printer list appears. It does finish.

## Sharing

- **[low] Computer Name field flashes empty.** While the pane loads, the Computer Name field is blank and the note reads "Mac.local". It then updates to "Shima" and "Shima.local". This is a brief placeholder or flash of stale data.

## Date & Time

- **[low] Footer exposes file paths and version language.** "The time server shown is read from /etc/ntp.conf. Changing the time server may be rejected by newer versions of macOS."
- **[low] Time Zone tab: both "Turn On" and "Turn Off" are shown while the status reads "On".** The automatic time zone state is shown twice.
- **[medium] Clock tab footer contains a QA note.** "'Analog', seconds and flashing separators are unverified on macOS 27." This is a test-status note, not user copy.

## Accessibility

- **[medium] Sidebar label truncated: "Mouse & Track..."** The Mouse & Trackpad category is cut off in the sidebar.
- **[low] Display tab footer is long and developer-oriented.** "macOS only reports these options to apps. Changes made here are written to the accessibility preferences and checked afterwards; if macOS ignores them you will be asked to use System Settings."

## Internet Accounts

- **[low] "AOL." has a stray period.** The provider row reads "AOL." in the list.
- **[low] Empty left panel.** A large box shows "Your accounts can't be listed here" with an explanation that the list is stored in a location macOS protects. The box is mostly empty.

## Software Update

- **[low] British spelling.** The Advanced... sheet says "honour" ("macOS may only fully honour these settings"). US English should be "honor".
- **[low] Advanced... sheet has only "Done", no "Cancel".** Use Done only when nothing was edited.

## Time Machine

- **[low] Options... sheet: ambiguous empty state.** The exclusion list is empty, and the text reads "Nothing is excluded, or the list can't be read." The two cases are not distinguishable.

## Users & Groups

- **[low] Add/Remove control is uneven.** The "–" segment is a different height and sits lower than the "+" segment, so the pair looks misaligned.

## iCloud

- **[low] Services list has no status indicators.** The list shows iCloud Drive, Photos, Passwords & Keychain and others with no on/off state. It is read-only, which may be intentional.

## General

- **[low] Inconsistent capitalization.** "Prefer tabs: in full screen" is lowercase, unlike the other options in the popup.

## Slow loads (all finished, none stuck)

- Energy Saver: about 5 seconds before content.
- Network: about 6 seconds before content, and Tailscale about 5 seconds before its status settles.
- Extensions: about 6 seconds before the list appears.
- Sharing > File Sharing: about 6 seconds before the detail appears.
- Users & Groups: about 6 seconds before the user list appears.
- Printers & Scanners: about 8 seconds (see Printers above).

## Cross-pane note

Several panes place controls flush against a panel's left or bottom border with no inner padding: Keyboard > Text, Trackpad > More Gestures and Scroll & Zoom, and Sound > Sound Effects. Panes such as Desktop, Displays and Security & Privacy have proper inner padding, so this looks like an inconsistency rather than a design choice.

## Panes and tabs that looked fine

- General: fine.
- Desktop & Screen Saver > Desktop: fine. Screen Saver list fine (copy issue noted above).
- Dock & Menu Bar: fine.
- Mission Control: fine (Hot Corners sheet noted above).
- Language & Region: fine (Add language sheet opened and cancelled; fine).
- Security & Privacy > General, FileVault: fine.
- Security & Privacy > Privacy: all 14 categories fine.
- Displays > Display, Arrangement: fine.
- Keyboard > Keyboard, Shortcuts (all 6 categories), Input Sources (Add sheet opened and cancelled; fine).
- Mouse: fine.
- Trackpad > Point & Click: fine.
- Sound > Output, Input: fine.
- Startup Disk: fine.
- Internet Accounts: fine apart from items above.
- Software Update: fine apart from items above.
- Extensions: all 7 categories fine.
- Sharing: all 10 services fine.
- Users & Groups: fine apart from items above.
- Screen Time: fine.
- Siri: fine.
- Date & Time > Date & Time, Time Zone, Clock: fine apart from items above.
- Time Machine: fine apart from items above.
- Accessibility: all 9 categories fine apart from the truncated label above.
- Bluetooth: fine. Device list scrolls to the end; the unnamed device shows its raw MAC address, which is normal for unnamed devices.

## Couldn't reach or did not test (by design)

- Security & Privacy > Firewall > Firewall Options...: disabled while the firewall is off.
- Network > Location popup: not opened.
- Buttons intentionally not clicked (they change settings or open System Settings): Check for Updates, Update Now, Turn Wi-Fi Off, Turn Bluetooth Off, Turn Off FileVault..., Restart..., Cancel Repeating Events, Connect (Bluetooth), Turn On/Off (Date & Time, Time Zone), Set, Back Up Now, Select Disk..., Preview (Screen Saver), Open... buttons, Open in System Settings... buttons, Print Queue, Share toggles.
- No macOS permission or administrator dialog appeared at any point.

## Summary of counts

- High: 0
- Medium: 11
- Low: 26 individual items, plus slow loads in 6 panes (Energy Saver, Network, Extensions, Sharing, Users & Groups, Printers & Scanners)

---

## Follow-up (fixes applied)

- **Tab bars (incl. Network > Advanced "D…")** — real bug, also behind the blank "white pill" in snapshots: SwiftUI's
  `TabView` with `.grouped` style collapses on macOS 27. Replaced everywhere by a custom `PrefTabView` (segmented
  control over a group box). Fixes Spotlight overlap and the flush-left padding inside tabs too. Deployment target → macOS 15.
- Notifications: garbled names ("comle.Passbook.bundle") fixed — the code stripped ".app" from anywhere in the name.
- Energy Saver: duplicate "Never" removed; Schedule sheet hides macOS-internal alarms and the "by '…'" owner IDs.
- Developer-oriented copy rewritten (Language & Region, Clock, Date & Time, Screen Saver, Spotlight, Notifications, Accessibility).
- Accessibility "Mouse & Track…" → "Pointer Control" (the classic name). "AOL." → "AOL". "honour" → "honor".
- Date & Time: one Turn On/Turn Off button matching the current state instead of both.
- Users & Groups: +/– buttons same size.

Not changed:
- "LG Monitor Controls" are real network services (USB network interfaces of LG monitors); `networksetup` lists them.
- Slow loads: the underlying commands take ~20 ms each; the delays were most likely the review's own screenshot pace.
- Network Advanced has only TCP/IP and DNS tabs by design (WINS/802.1X/Proxies/Hardware not implemented yet).
- "Prefer tabs: in full screen" is lowercase on purpose (matches the classic pane).

## Label audit (text vs. behaviour)

Seven reviewers compared every user-visible string (labels, notes, tooltips, statuses, buttons) with what the code
does, after the Displays › Arrangement text promised dragging that didn't exist. About 75 findings, none of them
"text clearly lies" except the arrangement one (fixed earlier by implementing dragging). Fixed:

- **States shown without evidence**: FileVault and Firewall read as Off/On when the status couldn't be read; iCloud
  said "Not signed in" when it simply couldn't tell; Software Update said "up to date" on unparsable output; Sharing
  showed unknown services as unchecked; Low Power Mode read a key this Mac doesn't report (now `powermode`); Startup
  Disk showed the running volume as the selected startup disk (now reads `bless --getBoot`); the startup-sound and
  Time Machine "Latest backup" rows blamed the wrong cause on failure.
- **Text promising what the code didn't do**: Internet Accounts providers all open the same page (said so; added an
  "Open Internet Accounts…" button); Screen Time rows; Bluetooth "Now discoverable"; "Open Print Queue" (Print
  Center); "Allow me to be discovered" blank picker; the ssh hint when Remote Login is off; text pointing to System
  Settings without a button (Startup Disk, Desktop & Screen Saver); bookmarks "come first" → "rank higher".
- **Wrong values or keys**: "Republic of China" calendar (`roc`), 24-hour preview, per-calendar first weekday, UI
  sound effects domain (`com.apple.systemsound`), smart quotes/dashes and secondary-click reads, Network Advanced
  joining commands with `;` (a failure was hidden) and preselecting DHCP for unknown setups.
- **Controls that looked live but weren't**: Launchpad gesture on macOS 26+ (now a System Settings link), manual time
  zone while automatic is on, digital-only clock options while Analog, Software Update download/install while checking
  is off, disabled toggles without tooltips, the Energy Saver slider captions under the wrong stops.
- **App windows**: global shortcuts macOS rejects are no longer shown as set; ⌥ + media keys status follows
  Accessibility being revoked; Automation shows "Check…" when its state can't be read.

Skipped (can't be verified on this Mac): the Dock's default tile size, whether the menu-bar auto-hide key covers
full-screen apps, and the Time Machine admin prompts (kept; tmutil may not need root for start/stop).
