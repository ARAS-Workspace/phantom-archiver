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
        let url = try XCTUnwrap(Bundle.main.url(forResource: language.rawValue, withExtension: "json", subdirectory: "translations"))
        return try XCTUnwrap(JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))[key], key)
    }

    func testLanguageIdentifiers() {
        XCTAssertEqual(LocalizationManager.Language(identifier: "tr-TR"), .tr)
        XCTAssertEqual(LocalizationManager.Language(identifier: "en-GB"), .en)
        XCTAssertEqual(LocalizationManager.Language(identifier: "de"), .en)
    }

    /// Each language names the other, the one the archive window's flag switches to.
    func testEachLanguageNamesTheOther() {
        XCTAssertEqual(LocalizationManager.Language.tr.other, .en)
        XCTAssertEqual(LocalizationManager.Language.en.other, .tr)
    }

    func testTheSavedChoiceWins() throws {
        defaults.set("tr", forKey: LocalizationManager.defaultsKey)
        let manager = LocalizationManager(defaults: defaults, environment: [:])
        XCTAssertEqual(manager.current, .tr)
        XCTAssertEqual(manager.t("menu_file"), try text("menu_file", in: .tr))
    }

    func testPhantomArchiverLangOverridesTheSavedChoice() {
        defaults.set("tr", forKey: LocalizationManager.defaultsKey)
        XCTAssertEqual(LocalizationManager(defaults: defaults, environment: [DebugVariable.language.rawValue: "en"]).current, .en)
    }

    /// The menus, the AppKit windows and the Quick Actions apply the language on didChange: it comes once, before
    /// the setter returns, and finds the new strings and the saved choice in place.
    func testChoosingALanguageAppliesSavesAndAnnouncesItOnce() throws {
        let manager = LocalizationManager(defaults: defaults, environment: [DebugVariable.language.rawValue: "en"])
        var announced: [String] = []
        let observer = NotificationCenter.default.addObserver(forName: LocalizationManager.didChange, object: manager,
                                                              queue: nil) { _ in
            let saved = self.defaults.string(forKey: LocalizationManager.defaultsKey) ?? "unsaved"
            announced.append("\(manager.current.rawValue) \(manager.t("menu_file")) \(saved)")
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        manager.current = .tr
        XCTAssertEqual(announced, ["tr \(try text("menu_file", in: .tr)) tr"])
    }

    /// The same language again is no change: no notification, no Observation, nothing saved.
    func testChoosingTheCurrentLanguageChangesNothing() {
        let manager = LocalizationManager(defaults: defaults, environment: [DebugVariable.language.rawValue: "en"])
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
        let manager = LocalizationManager(defaults: defaults, environment: [DebugVariable.language.rawValue: "en"])
        let text = expectation(description: "a view showing a text is drawn again")
        let language = expectation(description: "a view showing the language is drawn again")
        withObservationTracking { _ = manager.t("menu_file") } onChange: { text.fulfill() }
        withObservationTracking { _ = manager.current } onChange: { language.fulfill() }
        manager.current = .tr
        wait(for: [text, language], timeout: 1)
    }

    /// Operations read their texts on their own threads, while the main thread may be changing the language.
    func testTextsCanBeReadOffTheMainThreadWhileTheLanguageChanges() throws {
        let manager = LocalizationManager(defaults: defaults, environment: [DebugVariable.language.rawValue: "en"])
        let texts = Set(try LocalizationManager.Language.allCases.map { try text("menu_file", in: $0) })
        let readers = 4
        let read = expectation(description: "every text read off the main thread is one of the two")
        read.expectedFulfillmentCount = readers
        for _ in 0..<readers {
            DispatchQueue.global().async {
                if (0..<2_000).allSatisfy({ _ in texts.contains(manager.t("menu_file")) }) { read.fulfill() }
            }
        }
        for _ in 0..<100 {
            for language in LocalizationManager.Language.allCases { manager.current = language }
        }
        wait(for: [read], timeout: 10)
    }
}
