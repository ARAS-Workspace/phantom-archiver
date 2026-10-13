import AppKit
import XCTest
@testable import PhantomArchiver

/// The Settings window, unseen, on a store, a language manager and a RAR tool of the class's own: its checkboxes save
/// as they are pressed, the radio buttons switch the language, the RAR tool's button installs and removes, File
/// Associations… is shown, the lists show the settings, and one window comes forward when it is shown again. SwiftUI's
/// own controls are pressed and read through accessibility (Hosting.wakeAccessibility).
@MainActor
final class SettingsWindowTests: XCTestCase {
    private let suiteName = "Phantom-ArchiverTests-SettingsWindowTests"
    private var defaults: UserDefaults!
    private var store: PrefsStore!
    private var manager: LocalizationManager!
    private var version: String?
    private var installs = 0
    private var associations = 0

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        store = PrefsStore(defaults: defaults) { [unowned self] in version != nil }
        manager = LocalizationManager.preview(.en, defaults: defaults)
        version = nil
        installs = 0
        associations = 0
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        store = nil
        manager = nil
    }

    private func model() -> SettingsModel {
        let tool = RarToolService(isInstalled: { [unowned self] in version != nil }, version: { [unowned self] in version },
                                  install: { [unowned self] in installs += 1; version = "7.23" },
                                  remove: { [unowned self] in version = nil })
        return SettingsModel(store: store, localization: manager, tool: tool, showAssociations: { [unowned self] in associations += 1 })
    }

    /// A Settings window up and unseen, its accessibility tree woken.
    private func shown(_ model: SettingsModel) throws -> (Hosted<SettingsModel, SettingsView>, NSWindow) {
        let host = SettingsWindow.make(model, localization: manager)
        host.present(.window)
        Hosting.spin(0.2)
        let window = try XCTUnwrap(host.window)
        XCTAssertTrue(Hosting.wakeAccessibility(of: window), "SwiftUI built no accessibility tree")
        return (host, window)
    }

    private func t(_ key: String) -> String { manager.t(key) }

    func testTheCheckboxesSaveAsTheyArePressed() throws {
        let (host, window) = try shown(model())
        defer { host.dismiss() }
        for key in ["compress_solid", "compress_recovery_record", "prefs_reveal_after_extract", "prefs_reveal_after_compress",
                    "prefs_check_updates"] {
            XCTAssertTrue(Hosting.press(t(key), in: window), key)
        }
        XCTAssertEqual([store.solid, store.recoveryRecord, store.revealAfterExtract, store.revealAfterCompress, store.checkUpdates],
                       [true, true, false, false, false])
    }

    /// A radio button switches the language of the manager the window is drawn with; the app's stays as it was.
    func testTheRadioButtonsSwitchTheLanguage() throws {
        let app = loc.current
        let (host, window) = try shown(model())
        defer { host.dismiss() }
        let turkish = LocalizationManager.Language.tr
        XCTAssertEqual(Hosting.value("\(turkish.flag) \(turkish.displayName)", in: window), "0")
        XCTAssertTrue(Hosting.press("\(turkish.flag) \(turkish.displayName)", in: window))
        XCTAssertEqual(manager.current, .tr)
        XCTAssertEqual(loc.current, app)
        XCTAssertEqual(Hosting.value("\(turkish.flag) \(turkish.displayName)", in: window), "1")
        Hosting.spin(0.1)
        XCTAssertEqual(window.title, manager.t("prefs_title"), "the title kept its language")
        XCTAssertNotNil(Hosting.control(manager.t("compress_solid"), in: window), "the form kept its language")
    }

    /// Without a tool the button installs one; installed, the row names its version and the button removes it.
    func testTheRarToolsButton() throws {
        let model = model()
        let (host, window) = try shown(model)
        defer { host.dismiss() }
        XCTAssertNotNil(Hosting.control(t("prefs_rar_not_installed"), in: window))
        XCTAssertTrue(Hosting.press(t("prefs_rar_install"), in: window))
        XCTAssertEqual(installs, 1)
        Hosting.spin(0.1)
        XCTAssertNotNil(Hosting.control(manager.t("prefs_rar_installed", "7.23"), in: window))
        XCTAssertTrue(Hosting.press(t("prefs_rar_remove"), in: window))
        XCTAssertNil(version)
    }

    /// The form draws in the language of the manager it is given, whatever the app's: no text, nor RAR's name, is read
    /// from the app's own manager.
    func testTheFormDrawsInTheLanguageItIsGiven() throws {
        let language = loc.current
        let saved = UserDefaults.standard.object(forKey: LocalizationManager.defaultsKey)
        defer {
            loc.current = language
            UserDefaults.standard.set(saved, forKey: LocalizationManager.defaultsKey)
        }
        let turkish = LocalizationManager.preview(.tr, defaults: defaults)
        var drawn: [NSBitmapImageRep] = []
        for app in [LocalizationManager.Language.en, .tr] {
            loc.current = app
            drawn.append(try Hosting.image(SettingsView(model: PreviewFixtures.settings(rarVersion: nil)).environment(turkish)))
        }
        assertSameImage(drawn[0], drawn[1], "the form read the app's language")
    }

    func testFileAssociationsAreShown() throws {
        let (host, window) = try shown(model())
        defer { host.dismiss() }
        XCTAssertTrue(Hosting.press(t("action_file_associations"), in: window))
        XCTAssertEqual(associations, 1)
    }

    /// The format and level lists show the settings, RAR's name saying when it needs the tool. Choosing in a list is
    /// beyond a test: pressing one opens its menu.
    func testTheListsShowTheSettings() throws {
        store.defaultFormat = .rar5
        store.defaultLevel = 5
        let model = model()
        let (host, window) = try shown(model)
        defer { host.dismiss() }
        XCTAssertEqual(Hosting.value(t("compress_label_format"), in: window), t("format_rar5"))
        XCTAssertEqual(Hosting.value(t("compress_label_level"), in: window), t("level_best"))
        model.defaultFormat = .sevenZip
        model.defaultLevel = 0
        Hosting.spin(0.1)
        XCTAssertEqual(Hosting.value(t("compress_label_format"), in: window), "7z")
        XCTAssertEqual(Hosting.value(t("compress_label_level"), in: window), t("level_store"))
    }

    /// Shown again, the one Settings window comes forward and reads what changed meanwhile. It is the app's, on the
    /// app's settings: the setting it changes is put back as it was found, missing if it was missing.
    func testShownAgainTheOneWindowReadsTheSettingsAgain() throws {
        SettingsWindow.show()
        let first = try XCTUnwrap(SettingsWindow.shown)
        defer { first.window?.orderOut(nil) }
        XCTAssertTrue(try XCTUnwrap(first.window).isVisible)
        let found = Prefs.store.defaults.object(forKey: "DefaultSolid")
        defer { Prefs.store.defaults.set(found, forKey: "DefaultSolid") }
        let solid = Prefs.store.solid
        Prefs.store.solid = !solid
        SettingsWindow.show()
        XCTAssertTrue(SettingsWindow.shown === first)
        XCTAssertEqual(first.model.solid, !solid)
        XCTAssertEqual(first.window?.title, loc.t("prefs_title"))
    }
}
