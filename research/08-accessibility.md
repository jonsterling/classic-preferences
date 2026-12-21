# 08 - Accessibility settings: how a third-party helper could set them

Target: macOS 27 (Darwin 27.0, probed locally), with notes for 13-26. Goal: for each System Settings > Accessibility setting, find the best mechanism a non-App-Store app with a privileged helper could use to read or set it.

Ratings: ✅ public and stable | 🟡 works via defaults/private API/keystroke but undocumented, may need FDA or restart | 🔴 not feasible, deep-link only.

**Important:** Nothing was written. All checks were read-only (`defaults read`, `nm`/`strings`, web). Values below marked "observed" were seen in this machine's `defaults read` output. `defaults read` only lists keys that have been set, so a missing key does not prove the key does not exist.

## Key findings up front

1. **The domain split is not what the brief assumed.** On this Mac, `com.apple.universalaccess` holds only a few keys (zoom, hover text, Head pointer, Slow/Sticky Keys, Live Speech, MouseKeys history). Most display and motion options live in **`com.apple.Accessibility`**, e.g. `ReduceMotionEnabled`, `InvertColorsEnabled`, `DifferentiateWithoutColor`, `ButtonShapesEnabled`, `GrayscaleDisplay`, `DarkenSystemColors`, `EnhancedBackgroundContrastEnabled`, `FullKeyboardAccessEnabled`, `CommandAndControlEnabled`, `VoiceOverTouchEnabled`. There is no `reduceMotion` key in `com.apple.universalaccess` on this machine (observed absent, not proven nonexistent).
2. **Full Disk Access for `com.apple.universalaccess` is a real gotcha, but it is dated.** The dotfiles issue and Eclectic Light article describe `com.apple.universalaccess.plist` as protected from apps without FDA (Catalina/Mojave era). Not re-tested on 27. The Apple developer forum thread on FDA detection on macOS 27 (https://developer.apple.com/forums/thread/841091) was surfaced but not read.
3. **The only fully public, documented read/observe API is NSWorkspace.** `accessibilityDisplayShould*` properties are read-only, and `NSWorkspace.accessibilityDisplayOptionsDidChangeNotification` fires on change. There is no public setter for any Accessibility display option.
4. **Keystroke-based toggles are the most reliable "set" path for Zoom and VoiceOver**, not defaults writes. They depend on the user's keyboard-shortcut settings being enabled and on Accessibility permission for the posting process.
5. **Private symbols could not be verified locally.** On macOS 27 the framework binaries (UniversalAccess, AccessibilitySupport, MediaAccessibility, HIServices) are not on disk; they live in the dyld shared cache. `nm` and `strings` on the expected paths failed. Any `AXS*` or `UA*` symbol names below are from memory or community sources and are unverified.
6. **Live application of changes is unverified for every key.** No write was performed, so nothing here is tested for whether the running system picks up a change without a logout or accessibility daemon restart.

## Environment probe (read-only)

- `defaults read com.apple.universalaccess` (observed keys): `closeViewHotkeysEnabled closeViewZoomDisplayID closeViewZoomFactor closeViewZoomFactorBeforeTermination headMouseEnabled hoverTextEnabled hoverTypingEnabled liveSpeechEnabled slowKey slowKeyDelay stickyKey useStickyKeysShortcutKeys` plus a `History` dict.
- `defaults read com.apple.Accessibility` (observed keys): `AccessibilityEnabled ApplicationAccessibilityEnabled AutomationEnabled ButtonShapesEnabled CommandAndControlEnabled DarkenSystemColors DifferentiateWithoutColor EnhancedBackgroundContrastEnabled FullKeyboardAccessEnabled FullKeyboardAccessFocusRingEnabled GenericAccessibilityClientEnabled GrayscaleDisplay InvertColorsEnabled KeyRepeatDelay KeyRepeatEnabled KeyRepeatInterval ReduceMotionEnabled SpeakThisEnabled VoiceOverTouchEnabled VoiceOverTouchLanguageRotor AXSClassicInvertColorsPreference BrailleInputDeviceConnected`.
- `com.apple.speech.voice.prefs`: domain not found on this machine. The speech voice setting is stored elsewhere on 27, or not at all as a plist.
- `/System/Library/PrivateFrameworks/`: contains `UniversalAccess.framework`, `AccessibilitySupport.framework`, `CoreAccessibility.framework`, `VoiceControl.framework`, `LiveSpeechServices.framework`, `TextToSpeech.framework`, `VoiceShortcuts.framework`. `/System/Library/Frameworks/MediaAccessibility.framework` exists but has no `Headers` directory and no binary on disk.

## VoiceOver

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| VoiceOver on/off | Keystroke: Cmd+F5 posted via CGEvent (toggle, not set). AppleScript `tell application "VoiceOver" to enable voiceover` is unverified. | Toggle only; a keystroke script can break after macOS updates (AppleVis report). Needs Accessibility permission for the posting process. Key `VoiceOverTouchEnabled` observed in `com.apple.Accessibility`, but relation to Mac VoiceOver not confirmed. | No FDA; Accessibility (TCC) for event posting | Yes (keystroke) | 🟡 |
| VoiceOver Utility options | Not identified | Likely a separate `com.apple.VoiceOver4` domain (unverified, not on this machine's list). AppleScript scripting enablement is a VO Utility checkbox. | Unknown | Unknown | 🔴 |

## Zoom

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Zoom on/off | Keystroke Option+Cmd+8 via CGEvent (toggle) | Works only if "Use keyboard shortcuts" is enabled (`closeViewHotkeysEnabled`). Public `UAZoomEnabled` (ApplicationServices) is read-only per old headers. Private CGS zoom calls (`CGSSetZoomParameters` etc.) are risky and can leave the screen zoomed. | No FDA for keystroke | Yes | 🟡 |
| Use keyboard shortcuts for zoom | `defaults` `com.apple.universalaccess closeViewHotkeysEnabled -bool` | Documented as an Apple remote-config key (default false). Jamf has a per-user defaults workaround. | Likely FDA on 13+ (per dotfiles report, unverified on 27) | Unknown | 🟡 |
| Scroll gesture with modifier | `defaults` `closeViewScrollWheelToggle` | Boolean. Enables Control+scroll zoom (nix-darwin docs). The modifier key is not in the key list; assume Control. | Likely FDA for write | Unknown | 🟡 |
| Zoom style (full / split / PiP) | Not identified | No key found in any source. | Unknown | Unknown | 🔴 |
| Smooth images | `defaults` `closeViewSmoothImages` | Boolean (Apple remote config). | Likely FDA | Unknown | 🟡 |
| Zoom level (informational) | `defaults` `closeViewZoomFactor` | Observed key in `com.apple.universalaccess`. Remote config also lists `closeViewNearPoint`/`closeViewFarPoint` (0-40). | Likely FDA | Unknown | 🟡 |
| Hover text | `defaults` `hoverTextEnabled` | Observed key. Hover Text is a separate subsystem; live effect not verified. | Likely FDA | Unknown | 🟡 |
| Hover typing | `defaults` `hoverTypingEnabled` | Observed key. | Likely FDA | Unknown | 🟡 |

## Display

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Invert colors | `defaults` `com.apple.Accessibility InvertColorsEnabled` (observed); `com.apple.universalaccess whiteOnBlack` (Hexnode) | Two candidate names in two domains. `AXSClassicInvertColorsPreference` also observed. Public read: `NSWorkspace.accessibilityDisplayShouldInvertColors`. | Likely FDA for universalaccess; com.apple.Accessibility unverified | Unknown | 🟡 |
| Increase contrast | `defaults` `com.apple.Accessibility` `DarkenSystemColors` and `EnhancedBackgroundContrastEnabled` (observed names; mapping to the UI toggle unverified) | The brief's `increaseContrast` key does not appear on this machine. Public read: `NSWorkspace.accessibilityDisplayShouldIncreaseContrast`. | Unknown | Unknown | 🟡 |
| Reduce transparency | Key not observed on this machine | Community sources reference `reduceTransparency` (Keyboard Maestro, Hexnode script), but the key was not in the probe. Public read: `NSWorkspace.accessibilityDisplayShouldReduceTransparency`. | Likely FDA if it is in universalaccess | Unknown | 🟡 |
| Reduce motion | `defaults` `com.apple.Accessibility ReduceMotionEnabled` (observed) | The brief's `reduceMotion` in universalaccess is not present on this Mac. Public read is ✅: `NSWorkspace.accessibilityDisplayShouldReduceMotion` plus `accessibilityDisplayOptionsDidChangeNotification`. Write path is the defaults key only. | Unknown for com.apple.Accessibility | Unknown | 🟡 |
| Differentiate without color | `defaults` `com.apple.Accessibility DifferentiateWithoutColor` (observed) | Public read: `NSWorkspace.accessibilityDisplayShouldDifferentiateWithoutColor`. | Unknown | Unknown | 🟡 |
| Button shapes | `defaults` `com.apple.Accessibility ButtonShapesEnabled` (observed) | Public read not known. | Unknown | Unknown | 🟡 |
| Show window title icons | Not identified | No key in probe or sources. | Unknown | Unknown | 🔴 |
| Toolbar button shapes | Not identified | No key in probe or sources. | Unknown | Unknown | 🔴 |
| Pointer size | `defaults` `com.apple.universalaccess mouseDriverCursorSize` (real, 1-4) | Hexnode sample profile sets it as a real. Mouse & Trackpad pane in the USF guide. | Likely FDA | Unknown | 🟡 |
| Shake to locate / pointer outline and fill color | Not identified | Pointer outline and fill color keys not found. | Unknown | Unknown | 🔴 |
| Color filters on/off | `defaults` `com.apple.Accessibility GrayscaleDisplay` (observed); `com.apple.universalaccess grayscale` (Hexnode) | Two names again. Public read: none. | Likely FDA for universalaccess | Unknown | 🟡 |
| Color filter type (protanopia, etc.) | Not identified | No key found. | Unknown | Unknown | 🔴 |
| Color filter intensity | `defaults` `com.apple.universalaccess contrast` (real 0-1, Hexnode) | Unverified that this maps to filter intensity. | Likely FDA | Unknown | 🟡 |
| Text size per app | Not identified | Not in probe; not in any source. | Unknown | Unknown | 🔴 |

## Spoken Content

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| System voice | Not identified | `com.apple.speech.voice.prefs` domain does not exist on 27. Public `AVSpeechSynthesisVoice` only configures your own app's speech, not the system voice. | N/A | N/A | 🔴 |
| Speaking rate | Not identified | As above. | N/A | N/A | 🔴 |
| Speak selection | `defaults` `com.apple.Accessibility SpeakThisEnabled` (observed; name suggests Speak Selection, unverified) | Not confirmed against the UI toggle. | Unknown | Unknown | 🟡 |
| Speak announcements | Not identified | No key found. | Unknown | Unknown | 🔴 |
| Speak items under pointer | Not identified | No key found. | Unknown | Unknown | 🔴 |
| Typing feedback | Not identified | No key found. | Unknown | Unknown | 🔴 |

## Descriptions (audio descriptions)

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Audio descriptions on/off | Not identified | Deep-link anchor `Media_Descriptions` in the old pane list (unverified on 27). | N/A | N/A | 🔴 |

## Audio

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Flash screen on alert | `defaults` `com.apple.universalaccess flashScreen` | Boolean (Hexnode). | Likely FDA | Unknown | 🟡 |
| Play stereo as mono | `defaults` `com.apple.universalaccess stereoAsMono` | Boolean (Hexnode). | Likely FDA | Unknown | 🟡 |
| Background sounds | Not identified | No key found. | Unknown | Unknown | 🔴 |

## Captions

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Caption style (read) | MediaAccessibility `MACaptionAppearance*` getters (foreground/background color, window color, edge style, font, relative size) | Public per Apple's MediaAccessibility docs; used by Chromium to read the user domain. Readable only; setters are not public (Chromium's list includes `SetDisplayType` but Apple's page was not retrieved). | No FDA for reads | N/A | ✅ (read) |
| Caption style (write) | None public | Writing `com.apple.MediaAccessibility` defaults is unverified and undocumented. | Unknown | Unknown | 🔴 |
| Closed captions + SDH preference (read) | `MACaptionAppearanceGetDisplayType` (enum `MACaptionAppearanceDisplayType`) | Enum: automatic / forced-only / always-on. Always-on corresponds to "Prefer closed captions and SDH". | No FDA for reads | N/A | ✅ (read) |
| Closed captions + SDH preference (write) | Not identified | As above. | Unknown | Unknown | 🔴 |

## Voice Control

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Voice Control on/off | `defaults` `com.apple.Accessibility CommandAndControlEnabled` (observed) | Key name observed; live effect and whether a daemon restart is needed are unverified. | Unknown | Unknown | 🟡 |
| Vocabulary and commands | Not identified | Stored in the VoiceControl framework; no public key. | N/A | N/A | 🔴 |

## Keyboard

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Sticky Keys on/off | `defaults` `com.apple.universalaccess stickyKey` (observed); `stickyKeyBeepOnModifier`, `stickyKeyShowWindow` (Hexnode) | Also `useStickyKeysShortcutKeys` observed. | Likely FDA | Unknown | 🟡 |
| Slow Keys on/off and delay | `defaults` `com.apple.universalaccess slowKey` and `slowKeyDelay` (observed); `slowKeyBeepOn` (Hexnode) | Integer delay. | Likely FDA | Unknown | 🟡 |
| Full Keyboard Access | `defaults` `com.apple.Accessibility FullKeyboardAccessEnabled` (observed); `FullKeyboardAccessFocusRingEnabled` | Jamf (Mojave) suggested `NSGlobalDomain AppleKeyboardUIMode`, unverified on 27. | Unknown | Unknown | 🟡 |
| Accessibility Keyboard | Not identified | Toggle lives on the Keyboard page in Tahoe; no key found. | Unknown | Unknown | 🔴 |

## Pointer Control

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Mouse Keys on/off | `defaults` `com.apple.universalaccess mouseDriver` (Hexnode) | Related: `mouseDriverMaxSpeed` (int 1-32), `mouseDriverInitialDelay` (real), `mouseDriverIgnoreTrackpad`. | Likely FDA | Unknown | 🟡 |
| Alternate pointer actions | Not identified | No key found. | Unknown | Unknown | 🔴 |
| Head pointer on/off | `defaults` `com.apple.universalaccess headMouseEnabled` (observed) | Key observed; live effect unknown. | Likely FDA | Unknown | 🟡 |
| Spring-loading speed | `NSGlobalDomain` `com.apple.springing.delay` (community, unverified on 27) | Public read: none for this preference. | Unknown | Unknown | 🟡 |
| Double-click speed | Public read: `NSEvent.doubleClickInterval`. Write: `NSGlobalDomain com.apple.mouse.doubleClickThreshold` (community, unverified) | Read is public and stable. | Unknown for write | Unknown | ✅ (read) / 🟡 (write) |
| Trackpad scrolling inertia | Not identified | No key found in the probe or sources. | Unknown | Unknown | 🔴 |

## Switch Control

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Switch Control on/off, switches, scanning | Not identified | Only deep-link anchor `Switch` from an old pane list (unverified on 27). | N/A | N/A | 🔴 |

## Live Speech

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Live Speech on/off | `defaults` `com.apple.universalaccess liveSpeechEnabled` (observed) | Key observed; live effect unknown. | Likely FDA | Unknown | 🟡 |
| Live Speech phrases and voice | Not identified | No key found. | N/A | N/A | 🔴 |

## Personal Voice

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Personal Voice create/use | Not identified | No public or defaults mechanism found. | N/A | N/A | 🔴 |

## Vocal Shortcuts

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Vocal Shortcuts on/off and phrases | Not identified | Apple silicon only (Apple guide). No defaults key found. | N/A | N/A | 🔴 |

## Siri (type to Siri)

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Type to Siri | Not identified | No key found in probe or sources. | N/A | N/A | 🔴 |

## Accessibility Shortcut (⌥⌘F5 options)

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Shortcut on/off and which features it toggles | Not identified | Keys not found. The shortcut itself is a system hotkey. | N/A | N/A | 🔴 |

## Hearing Devices

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Hearing device pairing and settings | Not identified | Deep-link anchor `Hearing` (audio pane, unverified on 27). | N/A | N/A | 🔴 |

## Live Captions

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Live Captions on/off | Not identified | No key found. | N/A | N/A | 🔴 |

## Eye Tracking (macOS 26+)

| Setting | Mechanism | Specifics | Root/FDA? | Applies live? | Rating |
|---|---|---|---|---|---|
| Eye Tracking on/off | Not identified | One guide says Eye Tracking is not supported on Mac in Sequoia; Tahoe support unconfirmed. | N/A | N/A | 🔴 |

## Deep-link anchors (unverified on macOS 13+)

`x-apple.systempreferences:com.apple.preference.universalaccess?<anchor>`

Anchors reported in old System Preferences-era lists: `Seeing_Display`, `Seeing_Zoom`, `Seeing_Cursor`, `Seeing_ColorFilters`, `Seeing_VoiceOver`, `Captioning`, `Hearing`, `Keyboard`, `Mouse`, `Switch`, `Siri`, `Dictation`, `TextToSpeech`, `Dwell`, `Alternate_Pointer_Actions`, `Head_Pointer`, `Media_Descriptions`, `Accessibility_Shortcut`, `Virtual_Keyboard`, `General`. `Seeing_Display` was confirmed in one thread. `Hearing_Captions` was not found. Verify each on 27 with `open "x-apple.systempreferences:...?<anchor>"` before shipping.

## Caveats

- No writes were performed. Every "Applies live?" and "Root/FDA?" value is unverified.
- Framework symbol checks were blocked by the dyld shared cache. Private names (`UAZoomEnabled`, `UAGrayscaleSetEnabled`, `CGSSetCursorScale`, `CGDisplaySetInvertedPolarity`, `com.apple.universalaccess.changed`) were not confirmed to exist on 27. Only the public `CGDisplaySetInvertedPolarity` and CGS names came from older sources.
- Most FDA evidence is from Mojave/Catalina era. The `com.apple.Accessibility` domain may behave differently; not tested.
- The TidBITS Liquid Glass command (`defaults write -g com.apple.SwiftUI.DisableSolarium`) is unrelated to Accessibility settings and was not evaluated; not recommended without a separate check.
- Apple's MACaptionAppearanceDisplayType and MACaptionAppearanceGetDisplayType doc pages returned title only or 404; the public-status claim rests on Chromium's usage and the enum page's existence.
- The NSWorkspace property names and notification come from general knowledge; the Apple page returned title only.

## Sources

- https://www.hexnode.com/mobile-device-management/help/configuration-profile-for-macos-accessibility-settings.md (universalaccess key list and types)
- https://developer.apple.com/documentation/devicemanagement/accessibility.md (MDM Accessibility payload, `com.apple.universalaccess`)
- https://mynixos.com/nix-darwin/option/system.defaults.universalaccess.closeViewScrollWheelToggle
- https://www.hexnode.com/mobile-device-management/help/script-to-reduce-motion-and-transparency-on-macos-devices.md
- https://forum.keyboardmaestro.com/t/reduce-transparency/30676
- https://fr.github.com/mathiasbynens/dotfiles/issues/1039 (FDA and com.apple.universalaccess)
- https://eclecticlight.co/2020/03/04/how-macos-10-14-and-later-overrides-write-permission-on-some-files/
- https://developer.apple.com/forums/thread/841091 (FDA detection on macOS 27; surfaced, not read)
- https://community.jamf.com/general-discussions-2/enabling-the-zoom-accessibility-keyboard-setting-programmatically-16892
- https://applevis.com/forum/low-vision-accessibility-apple-products/zoom-toggling-options-macos
- https://applevis.com/comment/69684 (programmatic Zoom and Invert Colors)
- https://www.applevis.com/forum/macos-mac-apps/question-about-voiceover-apple-scripts
- https://www.macscripter.net/t/gui-scripting-lions-universal-access-prefs-pane/61925
- https://chromium.googlesource.com/chromium/src.git/+/fafff21/ui/native_theme/caption_style_mac.mm (MACaptionAppearance usage)
- https://developer.apple.com/documentation/mediaaccessibility/macaptionappearancedisplaytype.md (title only)
- https://developer.apple.com/documentation/appkit/nsworkspace/accessibilitydisplayshouldreducemotion (title only; sibling properties from general knowledge)
- https://mbsplugins.de/archive/2020-04-05/MacOS_System_Preference_Links (deep-link anchors)
- https://github.com/bvanpeski/SystemPreferences/blob/main/macos_preferencepanes-Ventura.md (pane anchors, Ventura)
- https://mcmw.abilitynet.org.uk/how-to-perform-actions-on-your-computer-using-vocal-shortcuts-in-macos-26-tahoe (Vocal Shortcuts, Apple silicon)
