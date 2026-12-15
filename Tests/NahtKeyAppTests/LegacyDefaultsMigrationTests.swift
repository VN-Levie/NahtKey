import Foundation
import XCTest
@testable import NahtKeyApp

final class LegacyDefaultsMigrationTests: XCTestCase {
    private struct Suites {
        let oldName = "NahtKey.tests.legacy.\(UUID().uuidString)"
        let newName = "NahtKey.tests.melab.\(UUID().uuidString)"
        let defaults: UserDefaults

        init() throws { defaults = try XCTUnwrap(UserDefaults(suiteName: newName)) }
        func run() {
            LegacyDefaultsMigration.migrate(defaults: defaults, domain: newName, legacyDomain: oldName)
        }
        func clean() {
            defaults.removePersistentDomain(forName: oldName)
            defaults.removePersistentDomain(forName: newName)
        }
        var current: [String: Any] { defaults.persistentDomain(forName: newName) ?? [:] }
    }

    func testLegacySettingsAvailableOnFirstReadAndOriginalDomainUntouched() throws {
        let suites = try Suites()
        defer { suites.clean() }
        var preferences = KeyboardPreferences()
        preferences.expandPhrases = true
        preferences.toggleShortcut = .controlOption
        let data = try JSONEncoder().encode(preferences)
        let source: [String: Any] = [
            "typingEnabled": false,
            "applicationTypingEnabled": ["example.one": true, "example.two": false],
            "inputMethod": "telex",
            KeyboardPreferences.storageKey: data,
            "SUEnableAutomaticChecks": false,
            "SUFeedURL": "ignored",
            "arbitraryLegacyKey": "ignored"
        ]
        suites.defaults.setPersistentDomain(source, forName: suites.oldName)
        suites.run()
        let saved = suites.current
        XCTAssertEqual(saved["typingEnabled"] as? Bool, false)
        XCTAssertEqual(saved["applicationTypingEnabled"] as? [String: Bool], ["example.one": true, "example.two": false])
        XCTAssertEqual(saved["inputMethod"] as? String, "telex")
        XCTAssertEqual(KeyboardPreferences.load(from: suites.defaults), preferences)
        XCTAssertEqual(saved["SUEnableAutomaticChecks"] as? Bool, false)
        XCTAssertNil(saved["SUFeedURL"])
        XCTAssertNil(saved["arbitraryLegacyKey"])
        XCTAssertTrue(NSDictionary(dictionary: source).isEqual(to: suites.defaults.persistentDomain(forName: suites.oldName) ?? [:]))
    }

    func testExistingMeLabChoicesWinAndMissingSettingsImport() throws {
        let suites = try Suites()
        defer { suites.clean() }
        suites.defaults.setPersistentDomain(["typingEnabled": false, "inputMethod": "telex",
                                             "applicationTypingEnabled": ["example.one": false],
                                             "SUEnableAutomaticChecks": true], forName: suites.oldName)
        suites.defaults.setPersistentDomain(["inputMethod": "vni", "SUEnableAutomaticChecks": false,
                                             "applicationTypingEnabled": ["example.one": true],
                                             "unrelatedSetting": "unchanged"], forName: suites.newName)
        suites.run()
        let saved = suites.current
        XCTAssertEqual(saved["inputMethod"] as? String, "vni")
        XCTAssertEqual(saved["SUEnableAutomaticChecks"] as? Bool, false)
        XCTAssertEqual(saved["applicationTypingEnabled"] as? [String: Bool], ["example.one": true])
        XCTAssertEqual(saved["typingEnabled"] as? Bool, false)
        XCTAssertEqual(saved["unrelatedSetting"] as? String, "unchanged")
    }

    func testSetupAlreadyImportedAndUserResetSettings() throws {
        let suites = try Suites()
        defer { suites.clean() }
        suites.defaults.setPersistentDomain(["typingEnabled": false], forName: suites.oldName)
        suites.defaults.setPersistentDomain(["MeLabImportedV1": true], forName: suites.newName)
        suites.run()
        XCTAssertNil(suites.current["typingEnabled"])
    }

    func testCleanInstallAndLateLegacyDefaultsAreIgnored() throws {
        let suites = try Suites()
        defer { suites.clean() }
        suites.run()
        XCTAssertEqual(Set(suites.current.keys), [LegacyDefaultsMigration.marker])
        XCTAssertEqual(KeyboardPreferences.load(from: suites.defaults), KeyboardPreferences())
        suites.defaults.setPersistentDomain(["inputMethod": "telex"], forName: suites.oldName)
        suites.run()
        XCTAssertNil(suites.current["inputMethod"])
    }

    func testResetAndUpdatedPreferencesAreNotReimported() throws {
        let suites = try Suites()
        defer { suites.clean() }
        suites.defaults.setPersistentDomain(["inputMethod": "telex", "typingEnabled": false], forName: suites.oldName)
        suites.run()
        suites.defaults.removeObject(forKey: "inputMethod")
        suites.defaults.set(true, forKey: "typingEnabled")
        suites.run()
        XCTAssertNil(suites.current["inputMethod"])
        XCTAssertEqual(suites.current["typingEnabled"] as? Bool, true)
    }

    func testRejectMalformedAndWrongPlistTypes() throws {
        let suites = try Suites()
        defer { suites.clean() }
        suites.defaults.setPersistentDomain(["typingEnabled": 1, "SUEnableAutomaticChecks": "true",
                                             "inputMethod": "unknown", "applicationTypingEnabled": ["example.one": 0],
                                             KeyboardPreferences.storageKey: Data("{}".utf8)], forName: suites.oldName)
        suites.run()
        XCTAssertEqual(Set(suites.current.keys), [LegacyDefaultsMigration.marker])
    }
}
