import Foundation

/// Which ByHost scope a preference lives in (`defaults` vs `defaults -currentHost`).
enum PrefHost {
    case any
    case current

    var cfHost: CFString { self == .any ? kCFPreferencesAnyHost : kCFPreferencesCurrentHost }
}

/// Thin wrapper around CFPreferences so writes go through cfprefsd (never edit plist files directly).
enum Prefs {
    static let global = "NSGlobalDomain"

    private static func appID(_ domain: String) -> CFString {
        domain == global ? kCFPreferencesAnyApplication : domain as CFString
    }

    static func value(_ key: String, domain: String, host: PrefHost = .any) -> Any? {
        CFPreferencesCopyValue(key as CFString, appID(domain), kCFPreferencesCurrentUser, host.cfHost)
    }

    static func get<T>(_ key: String, domain: String, host: PrefHost = .any, default defaultValue: T) -> T {
        let raw = value(key, domain: domain, host: host)
        if T.self == Bool.self, let b = coerceBool(raw) { return b as! T }
        if T.self == Int.self, let n = raw as? NSNumber { return n.intValue as! T }
        if T.self == Double.self, let n = raw as? NSNumber { return n.doubleValue as! T }
        if T.self == Double.self, let s = raw as? String, let d = Double(s) { return d as! T }
        return (raw as? T) ?? defaultValue
    }

    static func bool(_ key: String, domain: String, host: PrefHost = .any, default defaultValue: Bool = false) -> Bool {
        coerceBool(value(key, domain: domain, host: host)) ?? defaultValue
    }

    /// Writes (or removes, when `value` is nil) a preference and synchronizes it.
    /// Returns false when cfprefsd refused the write (e.g. a TCC-protected domain).
    @discardableResult
    static func set(_ key: String, _ value: Any?, domain: String, host: PrefHost = .any) -> Bool {
        let id = appID(domain)
        CFPreferencesSetValue(key as CFString, value.map { $0 as AnyObject }, id, kCFPreferencesCurrentUser, host.cfHost)
        return CFPreferencesSynchronize(id, kCFPreferencesCurrentUser, host.cfHost)
    }

    static func remove(_ key: String, domain: String, host: PrefHost = .any) {
        set(key, nil, domain: domain, host: host)
    }

    private static func coerceBool(_ raw: Any?) -> Bool? {
        switch raw {
        case let n as NSNumber: return n.boolValue
        case let s as String: return ["1", "yes", "true"].contains(s.lowercased())
        default: return nil
        }
    }
}
