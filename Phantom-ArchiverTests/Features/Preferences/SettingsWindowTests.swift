import AppKit
import XCTest
@testable import PhantomArchiver

/// The Settings window, unseen, on a store, a language manager and a RAR tool of the class's own: the language is
/// chosen in its list, its checkboxes save as they are pressed, the RAR tool's button installs and removes, File
/// Associations… is shown, the lists show the settings and save what is chosen in them, and one window comes forward
/// when it is shown again. Its AppKit controls are pressed and read through accessibility, as VoiceOver reads them, and
/// its lists chosen in as the mouse chooses.
@MainActor
final class SettingsWindowTests: XCTestCase {
    private let suiteName = "Phantom-ArchiverTests-SettingsWindowTests"
    private var defaults: UserDefaults!
    private var store: PrefsStore!
    private var manager: LocalizationManager!
    private var version: String?
    private var systemPath: String?
    private var installs = 0
    private var associations = 0

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        store = PrefsStore(defaults: defaults, rar: service)
        manager = LocalizationManager.preview(.en, defaults: defaults)
        version = nil
        systemPath = nil
        installs = 0
        associations = 0
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        store = nil
        manager = nil
    }

    /// The RAR tool the window shows, as `version` and `systemPath` say; installing it is counted.
    private var service: RarToolService {
        RarToolService(available: { [unowned self] in version != nil }, state: { [unowned self] in
            guard let version else { return .missing }
            return systemPath.map { .system(version: version, path: $0) } ?? .own(version: version)
        }, ensure: { [unowned self] in installs += 1; version = "7.23"; return true }, remove: { [unowned self] in version = nil })
    }

    private func model() -> SettingsModel {
        SettingsModel(store: store, tool: service, showAssociations: { [unowned self] in associations += 1 })
    }

    /// A Settings window up and unseen.
    private func shown(_ model: SettingsModel) throws -> (HostedAppKit<SettingsModel>, NSWindow) {
        let host = SettingsWindow.make(model, localization: manager)
        host.present(.window)
        Hosting.spin(0.2)
        return (host, try XCTUnwrap(host.window))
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

    /// The window follows a switch of the language it is drawn in, made elsewhere: its title, its form and its language
    /// list; the app's stays as it was.
    func testTheWindowFollowsItsLanguage() throws {
        let app = loc.current
        let (host, window) = try shown(model())
        defer { host.dismiss() }
        manager.current = .tr
        XCTAssertEqual(loc.current, app)
        XCTAssertTrue(Hosting.eventually { window.title == self.manager.t("prefs_title") }, "the title kept its language")
        XCTAssertTrue(Hosting.eventually { Hosting.control(self.manager.t("compress_solid"), in: window) != nil },
                      "the form kept its language")
        XCTAssertEqual(Hosting.value(t("prefs_label_language"), in: window), "Türkçe", "the list kept the language")
    }

    /// The language is chosen in the list at the top, which names each language in itself and shows the one the window
    /// is drawn in. The one chosen is taken at once, by the window's title and form, and saved; the app's own language
    /// stays as it was.
    func testTheLanguageIsChosenInItsList() throws {
        let app = loc.current
        let (host, window) = try shown(model())
        defer { host.dismiss() }
        let list = try XCTUnwrap(popUps(in: try XCTUnwrap(window.contentView)).first)
        XCTAssertEqual(list.itemTitles, ["English", "Türkçe"])
        XCTAssertEqual(Hosting.value(t("prefs_label_language"), in: window), "English")
        Hosting.choose(1, in: list)
        XCTAssertEqual(manager.current, .tr)
        XCTAssertEqual(defaults.string(forKey: LocalizationManager.defaultsKey), "tr")
        XCTAssertEqual(loc.current, app)
        XCTAssertTrue(Hosting.eventually { window.title == self.manager.t("prefs_title") }, "the title kept its language")
        XCTAssertTrue(Hosting.eventually { Hosting.value(self.manager.t("prefs_label_language"), in: window) == "Türkçe" },
                      "the form kept its language")
    }

    /// A language pack added to the app is listed by its name among the others and chosen as they are.
    func testAPackAddedToTheAppIsListedAndChosen() throws {
        let workspace = try Workspace()
        let folder = try Translations.folderWithAThirdLanguage(in: workspace, missing: "ok")
        manager = LocalizationManager(defaults: defaults, environment: [DebugVariable.language.name: "en"], packs: folder)
        let (host, window) = try shown(model())
        defer { host.dismiss() }
        let list = try XCTUnwrap(popUps(in: try XCTUnwrap(window.contentView)).first)
        XCTAssertEqual(list.itemTitles, ["Bahasa Indonesia", "English", "Türkçe"])
        Hosting.choose(0, in: list)
        XCTAssertEqual(manager.current.code, "id")
        let title = Translations.thirdText(try Translations.text("prefs_title", in: "en"))
        XCTAssertTrue(Hosting.eventually { window.title == title }, window.title)
    }

    /// Without a tool the button installs one; installed, the row names its version and the button removes it.
    func testTheRarToolsButton() throws {
        let model = model()
        let (host, window) = try shown(model)
        defer { host.dismiss() }
        XCTAssertTrue(Hosting.texts(in: window).contains(t("prefs_rar_not_installed")))
        XCTAssertTrue(Hosting.press(t("prefs_rar_install"), in: window))
        XCTAssertEqual(installs, 1)
        Hosting.spin(0.1)
        XCTAssertTrue(Hosting.texts(in: window).contains(manager.t("prefs_rar_installed", "7.23")))
        XCTAssertTrue(Hosting.press(t("prefs_rar_remove"), in: window))
        XCTAssertNil(version)
    }

    /// A tool the system has is named with its place, and the row shows no button.
    func testASystemToolHasNoButton() throws {
        version = "7.23"
        systemPath = "/opt/homebrew/bin/rar"
        let (host, window) = try shown(model())
        defer { host.dismiss() }
        XCTAssertTrue(Hosting.texts(in: window).contains(manager.t("prefs_rar_system", "7.23", "/opt/homebrew/bin/rar")))
        XCTAssertNil(Hosting.control(t("prefs_rar_remove"), in: window), "a button to remove the system's tool")
        XCTAssertNil(Hosting.control(t("prefs_rar_install"), in: window))
    }

    /// The form draws in the language of the manager it is given, whatever the app's: no text, nor RAR's name, is read
    /// from the app's own manager.
    func testTheFormDrawsInTheLanguageItIsGiven() throws {
        let language = loc.current
        let saved = Prefs.defaults.object(forKey: LocalizationManager.defaultsKey)
        defer {
            loc.current = language
            Prefs.defaults.set(saved, forKey: LocalizationManager.defaultsKey)
        }
        let turkish = LocalizationManager.preview(.tr, defaults: defaults)
        var drawn: [NSBitmapImageRep] = []
        for app in [LocalizationManager.Language.en, .tr] {
            loc.current = app
            let form = SettingsController(model: PreviewFixtures.settings(rarVersion: nil), localization: turkish)
            drawn.append(try Hosting.image(of: form.view))
        }
        assertSameImage(drawn[0], drawn[1], "the form read the app's language")
    }

    func testFileAssociationsAreShown() throws {
        let (host, window) = try shown(model())
        defer { host.dismiss() }
        XCTAssertTrue(Hosting.press(t("action_file_associations"), in: window))
        XCTAssertEqual(associations, 1)
    }

    /// The format and level lists show the settings, RAR's name saying when it needs the tool.
    func testTheListsShowTheSettings() throws {
        store.defaultFormat = .rar5
        store.defaultLevel = 5
        let model = model()
        let (host, window) = try shown(model)
        defer { host.dismiss() }
        let texts = Hosting.texts(in: window)
        for key in ["prefs_label_language", "prefs_section_quick_compress", "prefs_section_behaviour", "prefs_label_rar_tool",
                    "prefs_label_files"] {
            XCTAssertTrue(texts.contains(t(key)), key)
        }
        XCTAssertEqual(Hosting.value(t("compress_label_format"), in: window), t("format_rar5"))
        XCTAssertEqual(Hosting.value(t("compress_label_level"), in: window), t("level_best"))
        model.defaultFormat = .sevenZip
        model.defaultLevel = 0
        Hosting.spin(0.1)
        XCTAssertEqual(Hosting.value(t("compress_label_format"), in: window), "7z")
        XCTAssertEqual(Hosting.value(t("compress_label_level"), in: window), t("level_store"))
    }

    /// What is chosen in the format and level lists is saved.
    func testChoosingInTheListsSaves() throws {
        let (host, window) = try shown(model())
        defer { host.dismiss() }
        let lists = popUps(in: try XCTUnwrap(window.contentView))
        XCTAssertEqual(lists.count, 3, "the language, the format and the level")
        Hosting.choose(try XCTUnwrap(ArchiveFormat.allCases.firstIndex(of: .sevenZip)), in: lists[1])
        Hosting.choose(1, in: lists[2])
        XCTAssertEqual(store.defaultFormat, .sevenZip)
        XCTAssertEqual(store.defaultLevel, 1)
    }

    /// The window's lists, top to bottom.
    private func popUps(in view: NSView) -> [NSPopUpButton] {
        let own = (view as? NSPopUpButton).map { [$0] } ?? []
        return own + view.subviews.flatMap(popUps).sorted { $0.convert(NSPoint.zero, to: nil).y > $1.convert(NSPoint.zero, to: nil).y }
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
