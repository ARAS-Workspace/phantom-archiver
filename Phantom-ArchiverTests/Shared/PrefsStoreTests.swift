import XCTest
@testable import PhantomArchiver

/// The settings read and write through a store given its UserDefaults: here a suite of the tests' own, the same one
/// every time and emptied before and after each test, so the user's settings are never touched. Prefs is the app's
/// store, on Prefs.defaults: the standard defaults, and in a test run a domain of the run's own.
final class PrefsStoreTests: XCTestCase {
    private static let suite = "Phantom-ArchiverTests-PrefsStore"
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: Self.suite))
        defaults.removePersistentDomain(forName: Self.suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: Self.suite)
        defaults = nil
    }

    private func store(rar: Bool = false) -> PrefsStore { PrefsStore(defaults: defaults, rar: .standIn(available: rar)) }

    func testNothingSavedReadsAsTheDefaults() {
        let store = store()
        XCTAssertEqual(store.defaultFormat, .zip)
        XCTAssertEqual(self.store(rar: true).defaultFormat, .rar5)
        XCTAssertEqual(store.defaultLevel, 3)
        XCTAssertFalse(store.solid)
        XCTAssertFalse(store.recoveryRecord)
        XCTAssertTrue(store.revealAfterExtract)
        XCTAssertTrue(store.revealAfterCompress)
        XCTAssertTrue(store.checkUpdates)
    }

    /// Create Archive's last choices are kept under keys of their own, apart from the quick compression defaults
    /// Settings shows: none at first, read back as written, the level within 0 and 5, and gone once cleared.
    func testCreateArchivesChoicesAreKeptApart() {
        let store = store()
        XCTAssertNil(store.createChoices)
        let choices = PrefsStore.CreateChoices(format: .sevenZip, level: 1, solid: true, recoveryRecord: true)
        store.createChoices = choices
        XCTAssertEqual(store.createChoices, choices)
        XCTAssertNil(defaults.object(forKey: "DefaultFormat"), "the quick compression defaults changed")
        defaults.set(9, forKey: "CreateArchiveLevel")
        XCTAssertEqual(store.createChoices?.level, 5)
        store.createChoices = nil
        XCTAssertNil(store.createChoices)
        XCTAssertNil(defaults.object(forKey: "CreateArchiveSolid"))
    }

    /// The level stays within store (0) and best (5); a format the app no longer has reads as the default one.
    func testSavedValuesOutOfRangeReadAsTheNearestKnown() {
        defaults.set(9, forKey: "DefaultLevel")
        XCTAssertEqual(store().defaultLevel, 5)
        defaults.set(-2, forKey: "DefaultLevel")
        XCTAssertEqual(store().defaultLevel, 0)
        defaults.set(1, forKey: "DefaultFormat")
        XCTAssertEqual(store().defaultFormat, .zip)
        XCTAssertEqual(store(rar: true).defaultFormat, .rar5)
    }

    func testWhatIsSetIsSavedUnderItsKey() {
        let store = store()
        store.defaultFormat = .sevenZip
        store.defaultLevel = 5
        store.solid = true
        store.recoveryRecord = true
        store.revealAfterExtract = false
        store.revealAfterCompress = false
        store.checkUpdates = false
        let saved = defaults.persistentDomain(forName: Self.suite) ?? [:]
        XCTAssertEqual(saved as NSDictionary, [
            "DefaultFormat": ArchiveFormat.sevenZip.rawValue, "DefaultLevel": 5, "DefaultSolid": true, "DefaultRecovery": true,
            "RevealAfterExtract": false, "RevealAfterCompress": false, "CheckUpdates": false,
        ] as NSDictionary)
        XCTAssertEqual(self.store().defaultFormat, .sevenZip)
    }

    /// Prefs reads the app's own settings, the argument domain first, as the copies the tests start rely on
    /// (-RevealAfterExtract NO).
    /// A test run keeps the app's settings in a domain of its own, Phantom-ArchiverTests-Host, so a language switched in
    /// the run leaves the user's choice as it was. The test host wrote the user's own settings and put them back in
    /// tearDown, so that a run stopped halfway left its values there.
    func testATestRunKeepsItsSettingsApartFromTheUsers() throws {
        let domain = try XCTUnwrap(Bundle.main.bundleIdentifier)
        func users() -> String? { UserDefaults.standard.persistentDomain(forName: domain)?[LocalizationManager.defaultsKey] as? String }
        let before = users()
        let original = loc.current
        defer { loc.current = original }
        loc.current = original == .tr ? .en : .tr
        XCTAssertEqual(users(), before, "the user's language changed")
        XCTAssertEqual(Prefs.defaults.string(forKey: LocalizationManager.defaultsKey), loc.current.rawValue)
    }

    /// The app reaches its settings through Prefs.defaults alone: no other source names the standard defaults.
    func testOnlyPrefsNamesTheStandardDefaults() throws {
        let files = try XCTUnwrap(FileManager.default.enumerator(at: Repository.sources, includingPropertiesForKeys: nil))
        var found: [String] = []
        for case let url as URL in files where url.pathExtension == "swift" && url.lastPathComponent != "Prefs.swift" {
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
            for (index, line) in lines.enumerated() where line.contains("UserDefaults") && line.contains(".standard") {
                found.append("\(url.lastPathComponent):\(index + 1)")
            }
        }
        XCTAssertEqual(found, [], "the standard defaults are named")
    }

    func testPrefsIsTheAppsStore() {
        XCTAssertTrue(Prefs.store.defaults === Prefs.defaults)
        let standard = UserDefaults.standard
        let arguments = standard.volatileDomain(forName: UserDefaults.argumentDomain)
        standard.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        standard.setVolatileDomain(arguments.merging(["RevealAfterExtract": "NO", "DefaultLevel": "9"]) { $1 },
                                   forName: UserDefaults.argumentDomain)
        defer {
            standard.removeVolatileDomain(forName: UserDefaults.argumentDomain)
            standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
        }
        XCTAssertFalse(Prefs.revealAfterExtract)
        XCTAssertEqual(Prefs.defaultLevel, 5)
    }
}
