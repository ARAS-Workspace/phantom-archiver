import XCTest
@testable import PhantomArchiver

/// Settings without its window: each setting read from the store and saved as it changes, read again without being
/// saved, the RAR tool's row and the file associations, all on a store and a RAR tool of the class's own.
@MainActor
final class SettingsModelTests: XCTestCase {
    /// A RAR tool that is only a version, the app's own unless it sits at `systemPath`.
    private final class Tool {
        var version: String?
        var systemPath: String?
        var installs = 0
        var removals = 0
        var service: RarToolService {
            RarToolService(available: { [unowned self] in version != nil }, state: { [unowned self] in
                guard let version else { return .missing }
                return systemPath.map { .system(version: version, path: $0) } ?? .own(version: version)
            }, ensure: { [unowned self] in installs += 1; version = "7.23"; return true },
               remove: { [unowned self] in removals += 1; version = nil })
        }
    }

    private let suiteName = "Phantom-ArchiverTests-SettingsModelTests"
    private var defaults: UserDefaults!
    private var tool: Tool!
    private var store: PrefsStore!

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        tool = Tool()
        store = PrefsStore(defaults: defaults, rar: tool.service)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        store = nil
        tool = nil
    }

    private func model(associations: @escaping () -> Void = {}) -> SettingsModel {
        SettingsModel(store: store, tool: tool.service, showAssociations: associations)
    }

    func testItReadsTheStore() {
        store.defaultFormat = .sevenZip
        store.defaultLevel = 5
        store.solid = true
        store.recoveryRecord = true
        store.revealAfterExtract = false
        store.revealAfterCompress = false
        store.checkUpdates = false
        let model = model()
        XCTAssertEqual(model.defaultFormat, .sevenZip)
        XCTAssertEqual(model.defaultLevel, 5)
        XCTAssertEqual([model.solid, model.recoveryRecord, model.revealAfterExtract, model.revealAfterCompress, model.checkUpdates],
                       [true, true, false, false, false])
    }

    func testEachSettingIsSavedAsItChanges() {
        let model = model()
        model.defaultFormat = .tgz
        XCTAssertEqual(store.defaultFormat, .tgz)
        model.defaultLevel = 1
        XCTAssertEqual(store.defaultLevel, 1)
        model.solid = true
        XCTAssertTrue(store.solid)
        model.recoveryRecord = true
        XCTAssertTrue(store.recoveryRecord)
        model.revealAfterExtract = false
        XCTAssertFalse(store.revealAfterExtract)
        model.revealAfterCompress = false
        XCTAssertFalse(store.revealAfterCompress)
        model.checkUpdates = false
        XCTAssertFalse(store.checkUpdates)
    }

    /// Shown again, the window reads what changed meanwhile and saves nothing: a format the store works out, ZIP
    /// without the RAR tool and RAR 5 with it, stays worked out.
    func testReloadReadsWithoutSaving() {
        let model = model()
        XCTAssertEqual(model.defaultFormat, .zip)
        tool.version = "7.23"
        store.solid = true
        model.reload()
        XCTAssertEqual(model.defaultFormat, .rar5)
        XCTAssertEqual(model.rarTool, .own(version: "7.23"), "the tool was not read again")
        XCTAssertTrue(model.solid)
        XCTAssertNil(defaults.object(forKey: "DefaultFormat"), "the worked-out format was saved")
        tool.version = nil
        model.reload()
        XCTAssertEqual(model.defaultFormat, .zip)
    }

    /// Without a tool the row offers to install one; installed, it names its version and offers to remove it.
    func testTheRarToolsRow() {
        let model = model()
        XCTAssertEqual(model.toolStatus(loc), loc.t("prefs_rar_not_installed"))
        XCTAssertEqual(model.toolButtonTitle(loc), loc.t("prefs_rar_install"))
        model.toolAction()
        XCTAssertEqual(tool.installs, 1)
        XCTAssertEqual(model.rarTool, .own(version: "7.23"))
        XCTAssertEqual(model.toolStatus(loc), loc.t("prefs_rar_installed", "7.23"))
        XCTAssertEqual(model.toolButtonTitle(loc), loc.t("prefs_rar_remove"))
        model.toolAction()
        XCTAssertEqual(tool.removals, 1)
        XCTAssertEqual(model.rarTool, .missing)
        XCTAssertEqual(tool.installs, 1)
    }

    /// A tool the system has (in /usr/local/bin or Homebrew's) is named with its version and place, and the row offers
    /// no button: the app cannot remove it. Its Remove deleted only the app's own folder, and the tool stayed.
    func testASystemToolIsNamedAndLeftWhereItIs() {
        tool.version = "7.23"
        tool.systemPath = "/usr/local/bin/rar"
        let model = model()
        XCTAssertEqual(model.toolStatus(loc), loc.t("prefs_rar_system", "7.23", "/usr/local/bin/rar"))
        XCTAssertFalse(model.showsToolButton)
        model.toolAction()
        XCTAssertEqual(tool.installs + tool.removals, 0)
        XCTAssertEqual(model.title(of: .rar5, loc), ArchiveFormat.rar5.title(loc, rarAvailable: true))
    }

    /// RAR's name says when it needs the tool, in the language asked for, and follows the tool coming and going.
    func testTheFormatsNamesFollowTheTool() {
        let model = model()
        let other = LocalizationManager.preview(loc.current == .tr ? .en : .tr, defaults: defaults)
        XCTAssertEqual(model.title(of: .rar5, other), other.t("format_rar5"))
        XCTAssertNotEqual(other.t("format_rar5"), loc.t("format_rar5"))
        model.toolAction()
        XCTAssertEqual(model.title(of: .rar5, other), "RAR 5")
        XCTAssertEqual(model.title(of: .tar, other), other.t("format_tar"))
        XCTAssertEqual(model.title(of: .zip, other), "ZIP")
    }

    func testFileAssociationsAreShown() {
        var shown = 0
        model { shown += 1 }.associations()
        XCTAssertEqual(shown, 1)
    }
}
