import Observation
import XCTest
@testable import PhantomArchiver

/// The language layer on its own: an instance with defaults of its own, so the app's saved choice is untouched. The
/// suite is the same one every time and each test starts it empty: removing a suite leaves its file in
/// ~/Library/Preferences, so a suite named anew for each test left a file behind every run.
final class LocalizationManagerTests: XCTestCase {
    private let suiteName = "Phantom-ArchiverTests-LocalizationManager"
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
    }

    private func text(_ key: String, in language: LocalizationManager.Language) throws -> String {
        try Translations.text(key, in: language.code)
    }

    /// A pack put in the folder is a language without a change to the code: listed by its name among the bundle's, its
    /// own README missing, chosen, saved by its code and read, a text it lacks read in English, and chosen again at the
    /// next launch.
    func testAPackAddedToTheFolderIsALanguage() throws {
        let workspace = try Workspace()
        let folder = try Translations.folderWithAThirdLanguage(in: workspace, missing: "ok")
        let manager = LocalizationManager(defaults: defaults, environment: [DebugVariable.language.name: "en"], packs: folder)
        XCTAssertEqual(manager.languages.map(\.name), ["Bahasa Indonesia", "English", "Türkçe"])
        XCTAssertEqual(manager.languages.map(\.code), ["id", "en", "tr"])
        let third = try XCTUnwrap(manager.languages.first)
        XCTAssertNil(third.readme)
        manager.current = third
        XCTAssertEqual(defaults.string(forKey: LocalizationManager.defaultsKey), "id")
        XCTAssertEqual(manager.t("cancel"), Translations.thirdText(try Translations.text("cancel", in: "en")))
        let running = String(format: try Translations.text("quit_running_message", in: "en"), 2)
        XCTAssertEqual(manager.t("quit_running_message", 2), Translations.thirdText(running))
        XCTAssertEqual(manager.t("ok"), try Translations.text("ok", in: "en"), "a text the pack lacks is not read in English")
        XCTAssertEqual(LocalizationManager(defaults: defaults, environment: [:], packs: folder).current, third, "the saved choice is lost")
    }

    /// Only a pack named for the language its metadata names is a language: a file of another kind, a table of texts
    /// without metadata, and a pack under another language's name are left out.
    func testOnlyPacksNamedForTheirLanguageAreLanguages() throws {
        let workspace = try Workspace()
        let folder = try Translations.folderWithAThirdLanguage(in: workspace, missing: "ok")
        let fm = FileManager.default
        try fm.moveItem(at: folder.appendingPathComponent("id.json"), to: folder.appendingPathComponent("fr.json"))
        try Data(#"{"ok": "OK"}"#.utf8).write(to: folder.appendingPathComponent("it.json"))
        try fm.copyItem(at: folder.appendingPathComponent("tr.json"), to: folder.appendingPathComponent("tr.txt"))
        let manager = LocalizationManager(defaults: defaults, environment: [DebugVariable.language.name: "en"], packs: folder)
        XCTAssertEqual(manager.languages.map(\.code), ["en", "tr"])
    }

    /// A saved language whose pack is gone is no choice: the language is the one chosen without a saved choice.
    func testASavedLanguageWithoutItsPackIsNoChoice() {
        defaults.set("xx", forKey: LocalizationManager.defaultsKey)
        let manager = LocalizationManager(defaults: defaults, environment: [:])
        defaults.removeObject(forKey: LocalizationManager.defaultsKey)
        XCTAssertEqual(manager.current, LocalizationManager(defaults: defaults, environment: [:]).current)
        XCTAssertNotEqual(manager.t("menu_file"), "menu_file")
    }

    func testTheSavedChoiceWins() throws {
        defaults.set("tr", forKey: LocalizationManager.defaultsKey)
        let manager = LocalizationManager(defaults: defaults, environment: [:])
        XCTAssertEqual(manager.current, .tr)
        XCTAssertEqual(manager.t("menu_file"), try text("menu_file", in: .tr))
    }

    func testPhantomArchiverLangOverridesTheSavedChoice() {
        defaults.set("tr", forKey: LocalizationManager.defaultsKey)
        XCTAssertEqual(LocalizationManager(defaults: defaults, environment: [DebugVariable.language.name: "en"]).current, .en)
    }

    /// The menus, the AppKit windows and the Quick Actions apply the language on didChange: it comes once, before
    /// the setter returns, and finds the new strings and the saved choice in place.
    func testChoosingALanguageAppliesSavesAndAnnouncesItOnce() throws {
        let manager = LocalizationManager(defaults: defaults, environment: [DebugVariable.language.name: "en"])
        var announced: [String] = []
        let observer = NotificationCenter.default.addObserver(forName: LocalizationManager.didChange, object: manager,
                                                              queue: nil) { _ in
            let saved = self.defaults.string(forKey: LocalizationManager.defaultsKey) ?? "unsaved"
            announced.append("\(manager.current.code) \(manager.t("menu_file")) \(saved)")
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        manager.current = .tr
        XCTAssertEqual(announced, ["tr \(try text("menu_file", in: .tr)) tr"])
    }

    /// The same language again is no change: no notification, no Observation, nothing saved.
    func testChoosingTheCurrentLanguageChangesNothing() {
        let manager = LocalizationManager(defaults: defaults, environment: [DebugVariable.language.name: "en"])
        let announced = expectation(forNotification: LocalizationManager.didChange, object: manager)
        announced.isInverted = true
        let observed = expectation(description: "a view showing a text is drawn again")
        observed.isInverted = true
        withObservationTracking { _ = manager.t("menu_file") } onChange: { observed.fulfill() }
        manager.current = .en
        wait(for: [announced, observed], timeout: 0.2)
        XCTAssertNil(defaults.string(forKey: LocalizationManager.defaultsKey))
    }

    /// SwiftUI views follow the language through Observation: a body that shows a text, or the language itself, is
    /// drawn again when the language changes, without a notification or an .id of its own.
    func testViewsThatShowATextOrTheLanguageAreDrawnAgain() {
        let manager = LocalizationManager(defaults: defaults, environment: [DebugVariable.language.name: "en"])
        let text = expectation(description: "a view showing a text is drawn again")
        let language = expectation(description: "a view showing the language is drawn again")
        withObservationTracking { _ = manager.t("menu_file") } onChange: { text.fulfill() }
        withObservationTracking { _ = manager.current } onChange: { language.fulfill() }
        manager.current = .tr
        wait(for: [text, language], timeout: 1)
    }

    /// Operations read their texts on their own threads, while the main thread may be changing the language.
    func testTextsCanBeReadOffTheMainThreadWhileTheLanguageChanges() throws {
        let manager = LocalizationManager(defaults: defaults, environment: [DebugVariable.language.name: "en"])
        let texts = Set(try loc.languages.map { try text("menu_file", in: $0) })
        let readers = 4
        let read = expectation(description: "every text read off the main thread is one of the two")
        read.expectedFulfillmentCount = readers
        for _ in 0..<readers {
            DispatchQueue.global().async {
                if (0..<2_000).allSatisfy({ _ in texts.contains(manager.t("menu_file")) }) { read.fulfill() }
            }
        }
        for _ in 0..<100 {
            for language in loc.languages { manager.current = language }
        }
        wait(for: [read], timeout: 10)
    }
}
