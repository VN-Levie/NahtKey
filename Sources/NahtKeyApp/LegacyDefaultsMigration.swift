import Foundation
import CoreFoundation
import NahtKeyCore

/// Import only our own settings, after the process lock and before the
/// keyboard or Sparkle can observe defaults. The dictionary stays in place.
enum LegacyDefaultsMigration {
    static let marker = "nahtKey.didImportLegacyDefaults.v1"
    private static let meLabDomain = "vip.melab.nahtsoft.key"

    static func run() {
        guard Bundle.main.bundleIdentifier == meLabDomain else { return }
        migrate(defaults: .standard, domain: meLabDomain, legacyDomain: "vn.nahtkey.mac")
    }

    static func migrate(defaults: UserDefaults, domain: String, legacyDomain: String) {
        // Registered, argument and global defaults are not persisted choices.
        let current = defaults.persistentDomain(forName: domain) ?? [:]
        guard current[marker] == nil, current["MeLabImportedV1"] as? Bool != true else { return }
        let legacy = defaults.persistentDomain(forName: legacyDomain) ?? [:]
        for (key, value) in legacy where current[key] == nil {
            switch key {
            case "typingEnabled", "SUEnableAutomaticChecks":
                guard isBoolean(value) else { continue }
            case "inputMethod":
                guard let method = value as? String, InputMethod(rawValue: method) != nil else { continue }
            case "applicationTypingEnabled":
                guard let apps = value as? [String: Any],
                      apps.allSatisfy({ !$0.key.isEmpty && isBoolean($0.value) }) else { continue }
            case KeyboardPreferences.storageKey:
                guard let data = value as? Data,
                      (try? JSONDecoder().decode(KeyboardPreferences.self, from: data)) != nil else { continue }
            default:
                continue
            }
            defaults.set(value, forKey: key)
        }
        // A later reset of a setting must not revive stale preferences.
        defaults.set(true, forKey: marker)
    }

    private static func isBoolean(_ value: Any) -> Bool {
        // NSNumber(1) also bridges to Bool, but is a different plist type.
        guard let number = value as? NSNumber else { return false }
        return CFGetTypeID(number) == CFBooleanGetTypeID()
    }
}
