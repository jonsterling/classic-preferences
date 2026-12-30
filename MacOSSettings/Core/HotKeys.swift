import AppKit
import Carbon.HIToolbox

/// A key combination for the global shortcut, stored in this app's defaults.
struct KeyShortcut: Codable, Equatable {
    var keyCode: UInt16
    /// `NSEvent.ModifierFlags` raw value (command/option/control/shift only).
    var modifiers: UInt
    /// The key's character when it was recorded ("P", "F5", "Space").
    var keyName: String

    static let relevantModifiers: NSEvent.ModifierFlags = [.command, .option, .control, .shift]

    var modifierFlags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    var display: String {
        var text = ""
        if modifierFlags.contains(.control) { text += "⌃" }
        if modifierFlags.contains(.option) { text += "⌥" }
        if modifierFlags.contains(.shift) { text += "⇧" }
        if modifierFlags.contains(.command) { text += "⌘" }
        return text + keyName
    }

    var carbonModifiers: UInt32 {
        var flags: UInt32 = 0
        if modifierFlags.contains(.command) { flags |= UInt32(cmdKey) }
        if modifierFlags.contains(.option) { flags |= UInt32(optionKey) }
        if modifierFlags.contains(.control) { flags |= UInt32(controlKey) }
        if modifierFlags.contains(.shift) { flags |= UInt32(shiftKey) }
        return flags
    }

    /// A shortcut from a key press, or nil if it isn't usable globally (needs ⌘ or ⌃, unless it's a function key;
    /// macOS doesn't allow global hot keys with only ⌥ or ⇧⌥).
    init?(event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(Self.relevantModifiers)
        let name = Self.name(for: event)
        let isFunctionKey = name.hasPrefix("F") && name.count > 1 && Int(name.dropFirst()) != nil
        guard isFunctionKey || !modifiers.intersection([.command, .control]).isEmpty else { return nil }
        self.keyCode = event.keyCode
        self.modifiers = modifiers.rawValue
        self.keyName = name
    }

    private static let specialKeys: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7",
        kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13",
        kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19",
    ]

    private static func name(for event: NSEvent) -> String {
        if let special = specialKeys[Int(event.keyCode)] { return special }
        return (event.charactersIgnoringModifiers ?? "?").uppercased()
    }
}

/// One system-wide shortcut via Carbon's `RegisterEventHotKey`, which works without any permission.
@MainActor
final class GlobalHotKey {
    static let shared = GlobalHotKey()

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    fileprivate var action: (() -> Void)?

    /// Returns false when macOS refused the combination (e.g. it is already taken).
    @discardableResult
    func register(_ shortcut: KeyShortcut, action: @escaping () -> Void) -> Bool {
        unregister()
        self.action = action
        if handlerRef == nil {
            var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { GlobalHotKey.shared.action?() }
                return noErr
            }, 1, &type, nil, &handlerRef)
        }
        let id = EventHotKeyID(signature: OSType(0x5350_4343), id: 1) // 'SPCC'
        let status = RegisterEventHotKey(UInt32(shortcut.keyCode), shortcut.carbonModifiers, id,
                                         GetApplicationEventTarget(), 0, &hotKeyRef)
        if status != noErr {
            NSLog("RegisterEventHotKey failed: \(status)")
            hotKeyRef = nil
            return false
        }
        return true
    }

    func unregister() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        hotKeyRef = nil
        action = nil
    }
}

/// Takes over ⌥ + brightness / volume / keyboard-light keys, which macOS uses to open the matching System Settings
/// pane, and opens our pane instead. Needs an active event tap, so the app must have Accessibility access.
@MainActor
final class MediaKeyInterceptor {
    static let shared = MediaKeyInterceptor()

    /// `NX_KEYTYPE_*` → pane id and tab.
    private static let targets: [Int: (pane: String, tab: String?)] = [
        0: ("sound", "Output"), 1: ("sound", "Output"), 7: ("sound", "Output"),           // volume up/down, mute
        2: ("displays", "Display"), 3: ("displays", "Display"),                           // brightness up/down
        21: ("keyboard", "Keyboard"), 22: ("keyboard", "Keyboard"), 23: ("keyboard", "Keyboard"), // keyboard light
    ]

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    fileprivate var onKey: ((String, String?) -> Void)?

    var isRunning: Bool { tap != nil }

    /// Whether the tap exists and macOS hasn't switched it off.
    var isEnabled: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    /// Starts the tap. Returns false if macOS refused it (no Accessibility access).
    @discardableResult
    func start(onKey: @escaping (_ pane: String, _ tab: String?) -> Void) -> Bool {
        self.onKey = onKey
        guard tap == nil else { return true }
        let systemDefined = CGEventMask(1 << 14) // NX_SYSDEFINED
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: systemDefined, callback: { _, type, event, _ in
            MediaKeyInterceptor.shared.handle(type: type, event: event)
        }, userInfo: nil) else { return false }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        onKey = nil
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        guard type.rawValue == 14, let nsEvent = NSEvent(cgEvent: event), nsEvent.subtype.rawValue == 8 else {
            return Unmanaged.passUnretained(event)
        }
        let key = (nsEvent.data1 & 0xFFFF_0000) >> 16
        let isDown = ((nsEvent.data1 & 0xFF00) >> 8) == 0xA
        // Exactly ⌥ (⇧⌥ is fine-grained volume/brightness, which stays with macOS).
        let modifiers = nsEvent.modifierFlags.intersection(KeyShortcut.relevantModifiers)
        guard modifiers == .option, let target = Self.targets[key] else { return Unmanaged.passUnretained(event) }
        if isDown {
            DispatchQueue.main.async { self.onKey?(target.pane, target.tab) }
        }
        return nil // swallow both key down and up so System Settings doesn't open
    }
}
